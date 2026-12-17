import Foundation

/// Turns Antigravity hook lines in events.jsonl into agent events for the Antigravity desktop app, and watches
/// each running conversation's own database for a step waiting on your approval (no hook fires for that).
/// Conversations from Antigravity's CLI or IDE are dropped, and so are subagents: their parent's turn covers them.
public final class AntigravityMonitor {
    static let approvalCheckInterval: TimeInterval = 1
    static let titleRefreshInterval: TimeInterval = 5
    /// A running conversation with no hook for this long (Antigravity quit mid-turn) stops being checked for approvals.
    static let forgetAfter: TimeInterval = 3600

    public typealias Item = (event: AgentEvent, info: ConversationInfo, transcriptPath: String?)

    private struct Running {
        var cwd: String?
        var transcript: String?
        var waiting = false
        var lastHook: Date
    }

    private let tailer: LineTailer
    private let now: () -> Date
    private let summaries: () -> [String: AntigravityStore.Summary]?
    private let waitingForApproval: (String) -> Bool?
    private var known: [String: AntigravityStore.Summary] = [:]
    private var lastTitleRefresh = Date.distantPast
    private var lastApprovalCheck = Date.distantPast
    private var running: [String: Running] = [:]
    /// Conversations reported so far, so one that turns out to be a subagent can be taken back.
    private var reported: Set<String> = []
    private var retired: [ConversationID] = []

    public init(paths: Paths, startAtEnd: Bool = true, now: @escaping () -> Date = Date.init,
                summaries: (() -> [String: AntigravityStore.Summary]?)? = nil,
                waitingForApproval: ((String) -> Bool?)? = nil) {
        self.tailer = LineTailer(url: paths.eventsFile, startAtEnd: startAtEnd)
        self.now = now
        self.summaries = summaries ?? { AntigravityStore.summaries(at: paths.antigravitySummaries) }
        self.waitingForApproval = waitingForApproval ?? { id in
            AntigravityStore.isWaitingForApproval(conversationDB: paths.antigravityConversationsDir.appendingPathComponent("\(id).db"))
        }
    }

    /// Titles of the conversations Antigravity has summarized, by id (for matching its window title).
    public var titles: [String: String] { known.mapValues(\.title).filter { !$0.value.isEmpty } }

    /// Conversations its hooks have reported: the sidebar reader leaves these to the hooks.
    public var hookedIDs: Set<String> { reported }

    /// Conversations reported earlier that turned out to be subagents. Returns each once.
    public func takeRetired() -> [ConversationID] {
        defer { retired = [] }
        return retired
    }

    public func poll() -> [Item] {
        let events = tailer.readNewLines().compactMap(AntigravityHookEvent.parse(line:)).filter(\.isDesktopApp)
        if events.contains(where: { known[$0.conversationID]?.title.isEmpty ?? true }) { refreshTitles() }

        var out: [Item] = []
        for hook in events where known[hook.conversationID]?.parentID == nil {
            let id = hook.conversationID
            let signal = Self.signal(for: hook.kind)
            if signal == .done {
                running[id] = nil
            } else {
                var entry = running[id] ?? Running(lastHook: hook.at)
                entry.cwd = hook.cwd ?? entry.cwd
                entry.transcript = hook.transcriptPath ?? entry.transcript
                entry.lastHook = hook.at
                if signal == .working { entry.waiting = false }
                running[id] = entry
            }
            reported.insert(id)
            out.append((event(id, signal, at: hook.at), info(id, cwd: hook.cwd), hook.transcriptPath))
        }
        return out + approvalChanges()
    }

    /// A running conversation that starts or stops waiting on your approval: needs you, then working again.
    private func approvalChanges() -> [Item] {
        guard !running.isEmpty, now().timeIntervalSince(lastApprovalCheck) >= Self.approvalCheckInterval else { return [] }
        lastApprovalCheck = now()
        running = running.filter { now().timeIntervalSince($0.value.lastHook) < Self.forgetAfter }
        var out: [Item] = []
        for (id, entry) in running.sorted(by: { $0.key < $1.key }) {
            guard let waiting = waitingForApproval(id), waiting != entry.waiting else { continue }
            running[id]?.waiting = waiting
            out.append((event(id, waiting ? .needsYou : .activity, at: now()), info(id, cwd: entry.cwd), entry.transcript))
        }
        return out
    }

    private func event(_ id: String, _ signal: AgentSignal, at: Date) -> AgentEvent {
        AgentEvent(conversation: ConversationID(agent: .antigravity, id: id), signal: signal, at: at)
    }

    private func info(_ id: String, cwd: String?) -> ConversationInfo {
        ConversationInfo(title: known[id]?.title ?? "", folder: cwd)
    }

    /// Re-reads the summaries (at most every few seconds): a new conversation gets its title a little after it starts.
    private func refreshTitles() {
        guard now().timeIntervalSince(lastTitleRefresh) >= Self.titleRefreshInterval else { return }
        lastTitleRefresh = now()
        guard let fresh = summaries() else { return }
        known = fresh
        for id in reported where fresh[id]?.parentID != nil {
            reported.remove(id)
            running[id] = nil
            retired.append(ConversationID(agent: .antigravity, id: id))
        }
    }

    static func signal(for kind: AntigravityHookEvent.Kind) -> AgentSignal {
        switch kind {
        case .turnStarted: .working
        case .modelCall: .activity
        case .toolUse: .toolUse
        case .stopped(let backgroundRunning): backgroundRunning ? .activity : .done
        }
    }
}
