import AppKit
import ContextWindowCore
import Foundation

/// Polls the Claude, Codex and Antigravity sources and keeps the conversation queue up to date.
final class AgentMonitor {
    private(set) var queue = ConversationQueue()
    var onChange: (() -> Void)?

    static let staleAfter: TimeInterval = 600
    private let claude: ClaudeMonitor
    private let claudeIndex: ClaudeSessionIndex
    private let claudeFocus: ClaudeFocusTracker
    private var lastFocusRefresh = Date.distantPast
    private let codex: CodexMonitor
    private let codexTitles: CodexTitleIndex
    private let antigravity: AntigravityMonitor
    private var antigravityFocusReadAt = Date.distantPast
    private var lastAntigravityFocus: String?
    /// Transcript (Claude, Antigravity) or rollout log (Codex) per conversation, used to detect stale turns.
    private var activityFiles: [ConversationID: String] = [:]
    private var timers: [Timer] = []
    /// The agent apps' own UI, read through Accessibility: cloud thread/task status (they run no hooks or
    /// logs on this Mac), the open thread, and Claude's writing-vs-quiet signals.
    let claudeUI = AccessibilityTreeReader(bundleID: DeepLinker.bundleID(for: .claude))
    let codexUI = AccessibilityTreeReader(bundleID: DeepLinker.bundleID(for: .codex))
    let antigravityUI = AccessibilityTreeReader(bundleID: DeepLinker.bundleID(for: .antigravity), enablesFullTree: false)
    private let claudeUITracker = ClaudeUITracker()
    private let codexUITracker = CodexUITracker()
    private let antigravityUITracker = AntigravityUITracker()
    /// The latest read of Antigravity's sidebar, and when it was read.
    private var antigravityUIState = AntigravityUIState()
    private var antigravityUIReadAt = Date.distantPast
    /// Sidebar row node indices from the latest reads, for ↩ on threads without a deep link.
    private var claudeRows: [String: Int] = [:]
    private var codexRows: [String: Int] = [:]
    private var antigravityRows: [String: Int] = [:]
    /// The open Codex thread: a local thread id, or `title:<name>` for a cloud task.
    private(set) var focusedCodexThread: String?
    private var lastUISummary: [Agent: String] = [:]
    private var lastTitleRefresh = Date.distantPast

    init(paths: Paths) {
        Self.truncateIfLarge(paths.eventsFile, limit: 1 << 20)
        claudeIndex = ClaudeSessionIndex(directory: paths.claudeSessionsDir)
        claudeFocus = ClaudeFocusTracker(log: paths.claudeMainLog)
        claude = ClaudeMonitor(paths: paths, index: claudeIndex)
        codexTitles = CodexTitleIndex(url: paths.codexSessionIndex)
        codex = CodexMonitor(paths: paths, titles: codexTitles)
        antigravity = AntigravityMonitor(paths: paths)
    }

    func start() {
        claudeUI.onTree = { [weak self] nodes in self?.handleClaudeTree(nodes) }
        codexUI.onTree = { [weak self] nodes in self?.handleCodexTree(nodes) }
        antigravityUI.onTree = { [weak self] nodes in self?.handleAntigravityTree(nodes) }
        claudeUI.onTrustChange = { trusted in
            DebugLog.write(trusted ? "cloud: Accessibility granted, reading Claude, Codex and Antigravity"
                                   : "cloud: no Accessibility permission (menu bar icon → Settings ▸ Turn on cloud threads…)")
        }
        claudeUI.start()
        codexUI.start()
        antigravityUI.start()
        timers = [
            Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.poll() },
            Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.dropStale() },
        ]
    }

    /// The thread open in Claude Desktop: from Claude's own log (exact, includes cloud threads), else the
    /// session records' lastFocusedAt (re-read at most once a second).
    func focusedClaudeSession() -> String? {
        let fromLog = claudeFocus.focusedSession()
        if claudeFocus.hasSignal { return fromLog ?? StayCheck.noThread }  // null in Claude's log: no thread open
        if Date().timeIntervalSince(lastFocusRefresh) >= 1 {
            claudeIndex.refresh()
            lastFocusRefresh = Date()
        }
        return claudeIndex.mostRecentlyFocusedLocalID()
    }

    /// The conversation open in Antigravity, from its page read in the last 3 seconds (the highlighted sidebar row or
    /// the page's address); else matched from its window title (read at most every 0.5 s).
    func focusedAntigravity() -> String? {
        if Date().timeIntervalSince(antigravityUIReadAt) < 3 {
            if let open = antigravityUIState.openID { return open }
            if !antigravityUIState.rows.isEmpty { return StayCheck.noThread }
        }
        if Date().timeIntervalSince(antigravityFocusReadAt) < 0.5 { return lastAntigravityFocus }
        antigravityFocusReadAt = Date()
        let title = Self.windowTitle(bundleID: DeepLinker.bundleID(for: .antigravity))
        var titles = antigravity.titles
        for row in antigravityUIState.rows where !row.title.isEmpty { titles[row.id] = row.title }
        lastAntigravityFocus = AntigravityFocus.conversation(windowTitle: title, titles: titles)
        return lastAntigravityFocus
    }

    /// The title of an app's focused window, through Accessibility. nil without the permission or a real window.
    private static func windowTitle(bundleID: String) -> String? {
        guard AXIsProcessTrusted(),
              let pid = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.processIdentifier
        else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window, CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        let element = window as! AXUIElement
        var role: CFTypeRef?
        var title: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        guard role as? String == kAXWindowRole as String else { return nil }
        AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &title)
        return title as? String
    }

    private func handleClaudeTree(_ nodes: [UINode]) {
        let state = ClaudeUIParser.parse(nodes)
        claudeRows = Dictionary(ClaudeUIParser.sidebarThreads(nodes).map { ($0.thread.key, $0.index) }, uniquingKeysWith: { a, _ in a })
        logUI(.claude, "threads=\(state.threads.count) open=\(state.openTitle?.prefix(24) ?? "-") stop=\(state.openStopVisible) "
            + "step=\(state.openStepRunning) stream=\(state.openStreaming) "
            + "active=\(state.threads.filter { $0.status != .idle }.map { "\($0.title.prefix(20))=\($0.status)" })")
        let index = claudeIndex
        // Claude auto-titles a new thread a little after it starts: re-read the records (at most every 10 s)
        // when a row without an id matches no local session, so it isn't mistaken for a cloud thread.
        if state.threads.contains(where: { $0.key.hasPrefix("title:") && index.localID(forTitle: $0.title) == nil }),
           Date().timeIntervalSince(lastTitleRefresh) >= 10 {
            index.refresh()
            lastTitleRefresh = Date()
        }
        let events = claudeUITracker.update(state, focusedSession: focusedClaudeSession(), now: Date(),
                                            localIDForTitle: { index.localID(forTitle: $0) })
        let retired = claudeUITracker.takeRetired()
        for key in retired { queue.remove(ConversationID(agent: .claude, id: key)) }
        recordUI(events)
        if !retired.isEmpty, events.isEmpty { onChange?() }
    }

    private func handleCodexTree(_ nodes: [UINode]) {
        let state = CodexUIParser.parse(nodes)
        codexRows = CodexUIParser.rowButtons(nodes)
        let localTitles = codexTitles.allTitles
        // A default window title ("ChatGPT"/"Codex") is the new-chat screen: no thread open.
        focusedCodexThread = state.openTitle.map { codexTitles.id(forTitle: $0) ?? "title:\($0)" } ?? StayCheck.noThread
        logUI(.codex, "threads=\(state.threads.count) open=\(state.openTitle?.prefix(24) ?? "-") stop=\(state.openStopVisible) "
            + "working=\(state.threads.filter(\.working).map { String($0.title.prefix(20)) })")
        recordUI(codexUITracker.update(state, localTitles: localTitles, now: Date()))
    }

    private func handleAntigravityTree(_ nodes: [UINode]) {
        let state = AntigravityUIParser.parse(nodes)
        antigravityUIState = state
        antigravityUIReadAt = Date()
        antigravityRows = AntigravityUIParser.rowLinkIndices(nodes)
        let open = state.openID.flatMap { id in state.rows.first { $0.id == id }?.title.prefix(24) }
        logUI(.antigravity, "rows=\(state.rows.count) open=\(open ?? "-") waiting=\(state.openWaitingForInput) "
            + "busy=\(state.rows.filter { $0.status == .busy }.map { String($0.title.prefix(20)) })")
        recordUI(antigravityUITracker.update(state, hookedIDs: antigravity.hookedIDs, now: Date()))
    }

    private func recordUI(_ events: [(event: AgentEvent, info: ConversationInfo)]) {
        for item in events {
            let id = item.event.conversation
            // A side session another session started stays off the list, even while it's the open thread.
            if id.agent == .claude, claudeIndex.isSpawned(localID: id.id) { continue }
            // Keep a hook/log-provided title (same thread) unless the UI has one.
            let existing = queue.conversations[item.event.conversation]?.info
            let info = item.info.title.isEmpty ? (existing ?? item.info) : item.info
            record(item.event, info, file: nil)
        }
        if !events.isEmpty { onChange?() }
    }

    private func logUI(_ agent: Agent, _ summary: String) {
        guard lastUISummary[agent] != summary else { return }
        lastUISummary[agent] = summary
        DebugLog.write("ui \(agent.rawValue): " + summary)
    }

    /// Opens a thread that has no deep link by pressing its row in the app's sidebar.
    func pressSidebarRow(for id: ConversationID) -> Bool {
        switch id.agent {
        case .claude:
            return claudeRows[id.id].map { claudeUI.pressNode(at: $0) } ?? false
        case .codex:
            let title = id.id.hasPrefix("title:") ? String(id.id.dropFirst(6)) : codexTitles.title(for: id.id)
            return title.flatMap { codexRows[$0] }.map { codexUI.pressNode(at: $0) } ?? false
        case .antigravity:
            return antigravityRows[id.id].map { antigravityUI.pressNode(at: $0) } ?? false
        }
    }

    func markOpened(_ id: ConversationID) {
        queue.markOpened(id)
        onChange?()
    }

    private func poll() {
        var changed = false
        for item in claude.poll() {
            record(item.event, item.info, file: item.transcriptPath)
            changed = true
        }
        for item in codex.poll() {
            record(item.event, item.info, file: item.logPath)
            changed = true
        }
        for item in antigravity.poll() {
            record(item.event, item.info, file: item.transcriptPath)
            changed = true
        }
        for id in antigravity.takeRetired() {
            queue.remove(id)
            changed = true
        }
        if changed { onChange?() }
    }

    private func record(_ event: AgentEvent, _ info: ConversationInfo, file: String?) {
        DebugLog.write("event \(event.conversation.agent.rawValue):\(info.title.prefix(24)) \(event.signal)")
        queue.apply(event)
        queue.setInfo(info, for: event.conversation)
        if let file { activityFiles[event.conversation] = file }
    }

    private func dropStale() {
        let before = queue.conversations.count
        let files = activityFiles
        queue.dropStale(now: Date(), staleAfter: Self.staleAfter) { id in
            files[id].flatMap { (try? FileManager.default.attributesOfItem(atPath: $0))?[.modificationDate] as? Date }
        }
        if queue.conversations.count != before { onChange?() }
    }

    private static func truncateIfLarge(_ url: URL, limit: UInt64) {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? UInt64, size > limit else { return }
        try? Data().write(to: url)
    }
}
