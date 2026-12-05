import Foundation
import Testing
@testable import ContextWindowCore

// MARK: I3 — cw-hook keeps only the fields Context Window uses

@Test func hookRecordKeepsOnlyNeededFields() throws {
    let payload: [String: Any] = [
        "hook_event_name": "PostToolUse", "session_id": "cli-1", "transcript_path": "/t.jsonl",
        "notification_type": "permission_prompt", "tool_input": ["file": String(repeating: "x", count: 10_000)],
        "tool_response": "huge output", "prompt": "secret prompt text",
    ]
    let data = try #require(HookRecord.line(agent: "claude", payload: payload, now: Date(timeIntervalSince1970: 5)))
    let text = String(decoding: data, as: UTF8.self)
    #expect(text.hasSuffix("\n"))
    #expect(!text.contains("tool_input") && !text.contains("huge output") && !text.contains("secret prompt"))
    let event = try #require(ClaudeHookEvent.parse(line: String(text.dropLast())))
    #expect(event.kind == .toolUse)
    #expect(event.cliSessionID == "cli-1")
    #expect(event.transcriptPath == "/t.jsonl")
    #expect(data.count < 300)
}

// MARK: M6 — Codex events keep file order even with identical timestamps

@Test func codexKeepsOrderForIdenticalTimestamps() {
    let paths = Paths(home: makeTempDir())
    write("", to: paths.codexSessionIndex)
    let now = Date()
    let c = Calendar.current.dateComponents([.year, .month, .day], from: now)
    let dir = paths.codexSessionsDir.appendingPathComponent(String(format: "%04d/%02d/%02d", c.year!, c.month!, c.day!))
    let monitor = CodexMonitor(paths: paths, titles: CodexTitleIndex(url: paths.codexSessionIndex), now: { now })
    _ = monitor.poll()
    var lines = [#"{"timestamp":"2026-11-30T12:00:00.000Z","type":"session_meta","payload":{"id":"t","originator":"Codex Desktop"}}"#]
    var expected: [AgentSignal] = []
    for i in 0..<60 {
        let type = i % 2 == 0 ? "exec_approval_request" : "item_completed"
        lines.append(#"{"timestamp":"2026-11-30T12:00:01.000Z","type":"event_msg","payload":{"type":"\#(type)"}}"#)
        expected.append(i % 2 == 0 ? .needsYou : .activity)
    }
    write(lines.joined(separator: "\n") + "\n", to: dir.appendingPathComponent("r.jsonl"))
    #expect(monitor.poll().map(\.event.signal) == expected)
}

// MARK: I5 — resumed threads in older day folders are tracked

@Test func codexTracksResumedOldThread() {
    let paths = Paths(home: makeTempDir())
    write(#"{"id":"old","thread_name":"Old thread"}"# + "\n", to: paths.codexSessionIndex)
    let file = paths.codexSessionsDir.appendingPathComponent("2026/11/14/rollout-old.jsonl")
    write(#"{"timestamp":"2026-11-14T10:00:00.000Z","type":"session_meta","payload":{"id":"old","originator":"Codex Desktop"}}"# + "\n", to: file)
    let monitor = CodexMonitor(paths: paths, titles: CodexTitleIndex(url: paths.codexSessionIndex), now: Date.init)
    #expect(monitor.poll().isEmpty)
    append(#"{"timestamp":"2026-11-30T12:00:00.000Z","type":"event_msg","payload":{"type":"task_started"}}"# + "\n", to: file)
    let out = monitor.poll()
    #expect(out.map(\.event.signal) == [.working])
    #expect(out.first?.info.title == "Old thread")
}

// MARK: I2 / I4 — Claude misses are retried, and known misses don't rescan

private func claudeHome() -> Paths {
    let paths = Paths(home: makeTempDir())
    try! FileManager.default.createDirectory(at: paths.claudeSessionsDir.appendingPathComponent("acct/org"), withIntermediateDirectories: true)
    write("", to: paths.eventsFile)
    return paths
}
private func line(_ event: String, _ session: String) -> String {
    #"{"agent":"claude","receivedAt":1796000000,"payload":{"hook_event_name":"\#(event)","session_id":"\#(session)"}}"# + "\n"
}

@Test func claudeRetriesEventWhoseRecordArrivesLate() {
    let paths = claudeHome()
    let monitor = ClaudeMonitor(paths: paths, index: ClaudeSessionIndex(directory: paths.claudeSessionsDir))
    append(line("UserPromptSubmit", "cli-late"), to: paths.eventsFile)
    #expect(monitor.poll().isEmpty)
    write(#"{"sessionId":"local_late","cliSessionId":"cli-late","title":"Late","isArchived":false}"#,
          to: paths.claudeSessionsDir.appendingPathComponent("acct/org/local_late.json"))
    #expect(monitor.poll().map(\.event.signal) == [.working])
}

@Test func claudeDoesNotRescanForKnownMisses() {
    let paths = claudeHome()
    let index = ClaudeSessionIndex(directory: paths.claudeSessionsDir)
    let monitor = ClaudeMonitor(paths: paths, index: index)
    let base = index.refreshCount
    append(line("UserPromptSubmit", "cli-terminal"), to: paths.eventsFile)
    _ = monitor.poll()
    for _ in 0..<20 {
        append(line("PostToolUse", "cli-terminal"), to: paths.eventsFile)
        _ = monitor.poll()
    }
    #expect(index.refreshCount - base <= 2)
}

@Test func claudePendingEventsExpire() {
    let paths = claudeHome()
    var clock = Date(timeIntervalSince1970: 1000)
    let monitor = ClaudeMonitor(paths: paths, index: ClaudeSessionIndex(directory: paths.claudeSessionsDir), now: { clock })
    append(line("UserPromptSubmit", "cli-x"), to: paths.eventsFile)
    _ = monitor.poll()
    clock = clock.addingTimeInterval(11)
    _ = monitor.poll()
    write(#"{"sessionId":"local_x","cliSessionId":"cli-x","title":"X","isArchived":false}"#,
          to: paths.claudeSessionsDir.appendingPathComponent("acct/org/local_x.json"))
    #expect(monitor.poll().isEmpty)
}

// MARK: I7 — the popup delay counts from the conversation the user stayed on

private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 3_000_000 + s) }

@Test func popupDelayUsesStayedConversation() {
    let a = ConversationID(agent: .codex, id: "a"), b = ConversationID(agent: .claude, id: "local_b")
    var q = ConversationQueue()
    q.apply(AgentEvent(conversation: a, signal: .working, at: t(0)))
    q.apply(AgentEvent(conversation: b, signal: .working, at: t(300)))
    q.apply(AgentEvent(conversation: a, signal: .toolUse, at: t(1)))
    q.apply(AgentEvent(conversation: b, signal: .toolUse, at: t(300)))
    var p = PopupPolicy(popupDelay: 4)
    let onlyB: (ConversationID) -> Bool = { $0 == b }
    let early = p.update(now: t(301), queue: q, isPlaying: false, paused: false, eligible: onlyB)
    #expect(!early)
    let later = p.update(now: t(304), queue: q, isPlaying: false, paused: false, eligible: onlyB)
    #expect(later)
}

// MARK: I8 — conversations read directly in Claude Desktop leave the queue

@Test func seenClaudeConversationsAreTheFocusedReadyOnes() {
    let a = ConversationID(agent: .claude, id: "local_a"), b = ConversationID(agent: .claude, id: "local_b")
    let c = ConversationID(agent: .codex, id: "c")
    var q = ConversationQueue()
    q.apply(AgentEvent(conversation: a, signal: .done, at: t(0)))
    q.apply(AgentEvent(conversation: b, signal: .working, at: t(0)))
    q.apply(AgentEvent(conversation: c, signal: .done, at: t(0)))
    let claude = "com.anthropic.claudefordesktop"
    #expect(StayCheck.seen(in: q, frontmostBundleID: claude, focusedClaudeSession: "local_a", panelVisible: false) == [a])
    #expect(StayCheck.seen(in: q, frontmostBundleID: claude, focusedClaudeSession: "local_a", panelVisible: true).isEmpty)
    #expect(StayCheck.seen(in: q, frontmostBundleID: "com.google.Chrome", focusedClaudeSession: "local_a", panelVisible: false).isEmpty)
    #expect(StayCheck.seen(in: q, frontmostBundleID: claude, focusedClaudeSession: "local_b", panelVisible: false).isEmpty)
}

@Test func seenCodexThreadsFollowTheSameRule() {
    let local = ConversationID(agent: .codex, id: "019a-local"), cloud = ConversationID(agent: .codex, id: "title:Fix login")
    let busy = ConversationID(agent: .codex, id: "019b-busy")
    let claudeA = ConversationID(agent: .claude, id: "local_a")
    var q = ConversationQueue()
    for id in [local, cloud, claudeA] { q.apply(AgentEvent(conversation: id, signal: .done, at: t(0))) }
    q.apply(AgentEvent(conversation: busy, signal: .working, at: t(0)))
    let codex = "com.openai.codex"
    func seen(_ front: String, _ focused: String?, panel: Bool = false) -> [ConversationID] {
        StayCheck.seen(in: q, frontmostBundleID: front, focusedClaudeSession: "local_a", focusedCodexThread: focused, panelVisible: panel)
    }
    #expect(seen(codex, "019a-local") == [local])               // a local thread you're reading
    #expect(seen(codex, "title:Fix login") == [cloud])          // a cloud task you're reading
    #expect(seen(codex, "019a-local", panel: true).isEmpty)     // panel still up: not read yet
    #expect(seen(codex, "019b-busy").isEmpty)                   // still working
    #expect(seen(codex, StayCheck.noThread).isEmpty)            // new-chat screen
    #expect(seen(codex, nil).isEmpty)                           // unknown
    #expect(seen("com.google.Chrome", "019a-local").isEmpty)    // Codex not in front
}

// MARK: I1 — Space never arms once the user has typed while the game is up

@Test func spaceStaysDisarmedAfterTypingWhileShown() {
    #expect(!SpaceArming.shouldArm(enabled: true, panelVisible: true, playing: false, secondsSinceLastKey: 2, secondsSinceShown: 5))
    #expect(SpaceArming.shouldArm(enabled: true, panelVisible: true, playing: false, secondsSinceLastKey: 6, secondsSinceShown: 5))
    #expect(!SpaceArming.shouldArm(enabled: true, panelVisible: true, playing: false, secondsSinceLastKey: 1, secondsSinceShown: 0.5))
}

// MARK: I6 — settings.json: symlinks are followed, unreadable files are refused

@Test func settingsWriteFollowsSymlink() throws {
    let dir = makeTempDir()
    let real = dir.appendingPathComponent("dotfiles/settings.json")
    write("{}", to: real)
    let link = dir.appendingPathComponent("settings.json")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
    try SettingsFile.write(Data(#"{"a":1}"#.utf8), to: link)
    #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == real.path)
    #expect(String(decoding: try Data(contentsOf: real), as: UTF8.self) == #"{"a":1}"#)
}

@Test func settingsReadDistinguishesMissingFromUnreadable() throws {
    let dir = makeTempDir()
    #expect(try SettingsFile.read(dir.appendingPathComponent("none.json")) == nil)
    let locked = dir.appendingPathComponent("locked.json")
    write("{}", to: locked)
    try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: locked.path) }
    #expect(throws: (any Error).self) { try SettingsFile.read(locked) }
}
