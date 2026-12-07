import Foundation

/// Tracks the state of every known conversation and decides which one is "next".
public struct ConversationQueue: Sendable {
    public private(set) var conversations: [ConversationID: Conversation] = [:]
    /// When you last answered an agent: sent a prompt, or approved what a thread needed you for.
    public private(set) var lastAnsweredAt: Date?
    /// Background agents each thread launched that haven't finished, and when the latest one started.
    /// While any run, the thread's turn ending doesn't make it done: you're still waiting on it.
    private var background: [ConversationID: (ids: Set<String>, latest: Date)] = [:]
    /// How long a background wait may go without a sign of life before it's dropped as stale.
    public static let backgroundStaleAfter: TimeInterval = 3600

    public init() {}

    func hasBackgroundWork(_ id: ConversationID) -> Bool {
        !(background[id]?.ids.isEmpty ?? true)
    }

    public mutating func apply(_ event: AgentEvent) {
        let id = event.conversation
        let existing = conversations[id]
        switch event.signal {
        case .working:
            answered(at: event.at)
            set(id, .working, since: event.at, existing: existing, tool: nil, output: nil)  // new turn
        case .needsYou:
            set(id, .needsYou, since: event.at, existing: existing, tool: existing?.lastToolAt, output: existing?.lastOutputAt)
        case .done where hasBackgroundWork(id):
            // The main turn ended, but a background agent is still working for it.
            if existing?.state != .working {
                set(id, .working, since: event.at, existing: existing, tool: existing?.lastToolAt, output: existing?.lastOutputAt)
            }
        case .done:
            let since = existing?.state == .done ? existing!.since : event.at
            set(id, .done, since: since, existing: existing, tool: existing?.lastToolAt, output: existing?.lastOutputAt)
        case .activity:
            if existing?.state == .needsYou {
                answered(at: event.at)
                set(id, .working, since: event.at, existing: existing, tool: existing?.lastToolAt, output: existing?.lastOutputAt)
            }
        case .toolUse:
            switch existing?.state {
            case .working?:
                conversations[id]?.lastToolAt = event.at
            case .needsYou?:
                answered(at: event.at)
                set(id, .working, since: event.at, existing: existing, tool: event.at, output: existing?.lastOutputAt)
            case nil:
                // A command from a conversation we didn't see start (e.g. the app restarted mid-turn).
                set(id, .working, since: event.at, existing: nil, tool: event.at, output: nil)
            case .done?:
                break
            }
        case .output:
            if existing?.state == .working { conversations[id]?.lastOutputAt = event.at }
        case .backgroundStarted(let agent):
            var entry = background[id] ?? (ids: [], latest: event.at)
            entry.ids.insert(agent)
            entry.latest = max(entry.latest, event.at)
            background[id] = entry
            // Read after the turn's Stop (the two arrive by different routes): the wait isn't over.
            if existing == nil || (existing?.state == .done && existing!.since >= event.at) {
                set(id, .working, since: event.at, existing: existing, tool: existing?.lastToolAt, output: existing?.lastOutputAt)
            }
        case .backgroundFinished(let agent):
            // The main agent picks up the report in a turn of its own, whose Stop ends the wait.
            background[id]?.ids.remove(agent)
            if background[id]?.ids.isEmpty == true { background[id] = nil }
        }
    }

    private mutating func answered(at date: Date) {
        lastAnsweredAt = max(lastAnsweredAt ?? date, date)
    }

    public mutating func setInfo(_ info: ConversationInfo, for id: ConversationID) {
        conversations[id]?.info = info
    }

    /// Forgets a conversation that turned out to be another one seen twice.
    public mutating func remove(_ id: ConversationID) {
        conversations[id] = nil
        background[id] = nil
    }

    public mutating func markOpened(_ id: ConversationID) {
        conversations[id] = nil
    }

    /// Removes working conversations with no sign of life for `staleAfter`: the later of their last
    /// state change and `lastActivity` (e.g. transcript modification time) is too old. A background agent
    /// works out of the thread's sight, so a thread waiting on one gets `backgroundStaleAfter` from its launch.
    /// The decision lives here so callers never read the queue while it's being mutated.
    public mutating func dropStale(now: Date, staleAfter: TimeInterval, lastActivity: (ConversationID) -> Date?) {
        for (id, conversation) in conversations where conversation.state == .working {
            var alive = max(conversation.since, lastActivity(id) ?? conversation.since)
            var limit = staleAfter
            if let waiting = background[id] {
                alive = max(alive, waiting.latest)
                limit = max(staleAfter, Self.backgroundStaleAfter)
            }
            if now.timeIntervalSince(alive) > limit {
                conversations[id] = nil
                background[id] = nil
            }
        }
    }

    public var anyWorking: Bool {
        conversations.values.contains { $0.state == .working }
    }

    public var earliestWorkingSince: Date? {
        earliestWorkingSince { _ in true }
    }

    public func earliestWorkingSince(where include: (ConversationID) -> Bool) -> Date? {
        conversations.values.filter { $0.state == .working && include($0.id) }.map(\.since).min()
    }

    /// The conversation to open next: needs-you first, then done; oldest first within each.
    public func next() -> Conversation? {
        ordered().first { $0.state != .working }
    }

    /// Where Enter takes you. One key, one habit: Enter always means "back to the agent".
    /// Needs you first; then the thread you were waiting on (`preferring`) once it's done; then the oldest
    /// done; then the thread you were waiting on; then the one you most recently prompted.
    public func returnTarget(preferring pinned: ConversationID? = nil) -> Conversation? {
        let ordered = ordered()
        if let needsYou = ordered.first(where: { $0.state == .needsYou }) { return needsYou }
        if let pinned, let waited = conversations[pinned], waited.state == .done { return waited }
        if let done = ordered.first(where: { $0.state == .done }) { return done }
        if let pinned, let waited = conversations[pinned] { return waited }
        return conversations.values.filter { $0.state == .working }.max { $0.since < $1.since }
    }

    /// Rows for the status list: the thread you're waiting on (pinned) first, then needs you, done (oldest
    /// first), and other working threads (newest first), capped at `limit`; `hidden` counts the rest.
    public func stack(pinned: ConversationID?, limit: Int) -> (rows: [Conversation], hidden: Int) {
        func rank(_ c: Conversation) -> Int {
            switch c.state {
            case .needsYou: 0
            case .done: 1
            case .working: 2
            }
        }
        var rest = conversations.values.filter { $0.id != pinned }.sorted { a, b in
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            return a.state == .working ? a.since > b.since : (a.since, a.id.id) < (b.since, b.id.id)
        }
        if let pinned, let first = conversations[pinned] { rest.insert(first, at: 0) }
        return (Array(rest.prefix(limit)), max(0, rest.count - limit))
    }

    /// Display order for the queue strip: needs-you, done, working; oldest first within each.
    public func ordered() -> [Conversation] {
        func rank(_ s: ConversationState) -> Int {
            switch s {
            case .needsYou: 0
            case .done: 1
            case .working: 2
            }
        }
        return conversations.values.sorted {
            (rank($0.state), $0.since, $0.id.id) < (rank($1.state), $1.since, $1.id.id)
        }
    }

    private mutating func set(_ id: ConversationID, _ state: ConversationState, since: Date, existing: Conversation?,
                              tool: Date?, output: Date?) {
        conversations[id] = Conversation(id: id, state: state, since: since, info: existing?.info, lastToolAt: tool, lastOutputAt: output)
    }
}
