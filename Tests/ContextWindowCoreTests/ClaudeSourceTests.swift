import Foundation
import Testing
@testable import ContextWindowCore

private func fixture(_ name: String) -> URL {
    Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appendingPathComponent(name)
}

private func hookLine(_ event: String, session: String, extra: String = "") -> String {
    #"{"agent":"claude","receivedAt":1796000000,"payload":{"hook_event_name":"\#(event)","session_id":"\#(session)","transcript_path":"/tmp/t.jsonl"\#(extra)}}"#
}

/// A temp home with the fixture session records copied into place.
private func makeHome() -> Paths {
    let paths = Paths(home: makeTempDir())
    try! FileManager.default.createDirectory(at: paths.claudeSessionsDir.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! FileManager.default.copyItem(at: fixture("claude-code-sessions"), to: paths.claudeSessionsDir)
    write("", to: paths.eventsFile)
    return paths
}

@Test func parsesEachHookKind() throws {
    let lines = try String(contentsOf: fixture("claude-hook-lines.jsonl"), encoding: .utf8)
        .split(separator: "\n").map(String.init)
    let kinds = lines.map { ClaudeHookEvent.parse(line: $0)?.kind }
    #expect(kinds == [.promptSubmitted, .needsInput, nil, .toolUse, .stopped, nil, .needsInput, nil])
    let first = try #require(ClaudeHookEvent.parse(line: lines[0]))
    #expect(first.cliSessionID == "cli-1")
    #expect(first.transcriptPath == "/tmp/t.jsonl")
    #expect(first.at == Date(timeIntervalSince1970: 1_796_000_000.5))
}

@Test func indexMapsBothCliIDsAndSkipsArchived() {
    let index = ClaudeSessionIndex(directory: fixture("claude-code-sessions"))
    index.refresh()
    #expect(index.record(forCLISession: "cli-1")?.localID == "local_aaa")
    #expect(index.record(forCLISession: "cli-1b")?.title == "Fix login")
    #expect(index.record(forCLISession: "cli-old") == nil)
}

@Test func monitorEmitsWorkingWithLocalIDAndTitle() throws {
    let paths = makeHome()
    let monitor = ClaudeMonitor(paths: paths, index: ClaudeSessionIndex(directory: paths.claudeSessionsDir))
    append(hookLine("UserPromptSubmit", session: "cli-1") + "\n", to: paths.eventsFile)
    let out = monitor.poll()
    let item = try #require(out.first)
    #expect(out.count == 1)
    #expect(item.event.conversation == ConversationID(agent: .claude, id: "local_aaa"))
    #expect(item.event.signal == .working)
    #expect(item.info == ConversationInfo(title: "Fix login", folder: "/tmp/proj"))
    #expect(item.transcriptPath == "/tmp/t.jsonl")
}

@Test func monitorMapsAllSignals() {
    let paths = makeHome()
    let monitor = ClaudeMonitor(paths: paths, index: ClaudeSessionIndex(directory: paths.claudeSessionsDir))
    let lines = [
        hookLine("Notification", session: "cli-1", extra: #","notification_type":"permission_prompt""#),
        hookLine("PostToolUse", session: "cli-1"),
        hookLine("Stop", session: "cli-1"),
    ]
    append(lines.joined(separator: "\n") + "\n", to: paths.eventsFile)
    #expect(monitor.poll().map(\.event.signal) == [.needsYou, .toolUse, .done])
}

@Test func monitorDropsUnknownSessions() {
    let paths = makeHome()
    let monitor = ClaudeMonitor(paths: paths, index: ClaudeSessionIndex(directory: paths.claudeSessionsDir))
    append(hookLine("UserPromptSubmit", session: "cli-zzz") + "\n", to: paths.eventsFile)
    #expect(monitor.poll().isEmpty)
}

// A session another session started (a side session) is that session's business, not a row of its own.

@Test func indexMarksSessionsStartedByAnotherSession() {
    let index = ClaudeSessionIndex(directory: fixture("claude-code-sessions"))
    index.refresh()
    #expect(index.record(forCLISession: "cli-kid")?.isSpawned == true)
    #expect(index.record(forCLISession: "cli-1")?.isSpawned == false)
    #expect(index.isSpawned(localID: "local_kid"))
    #expect(!index.isSpawned(localID: "local_aaa"))
    #expect(index.localID(forTitle: "Task 4: storage") == "local_kid")   // still known, so its sidebar row isn't taken for a cloud thread
}

@Test func monitorIgnoresSessionsStartedByAnotherSession() {
    let paths = makeHome()
    let monitor = ClaudeMonitor(paths: paths, index: ClaudeSessionIndex(directory: paths.claudeSessionsDir))
    append([hookLine("UserPromptSubmit", session: "cli-kid"), hookLine("Stop", session: "cli-kid")]
        .joined(separator: "\n") + "\n", to: paths.eventsFile)
    #expect(monitor.poll().isEmpty)
    #expect(monitor.poll().isEmpty)   // not held and retried either
}

@Test func monitorRefreshesIndexOnMiss() {
    let paths = makeHome()
    let monitor = ClaudeMonitor(paths: paths, index: ClaudeSessionIndex(directory: paths.claudeSessionsDir))
    _ = monitor.poll()  // builds the index without the new record
    write(#"{"sessionId":"local_new","cliSessionId":"cli-new","title":"Brand new","isArchived":false}"#,
          to: paths.claudeSessionsDir.appendingPathComponent("acct/org/local_new.json"))
    append(hookLine("UserPromptSubmit", session: "cli-new") + "\n", to: paths.eventsFile)
    #expect(monitor.poll().map(\.event.conversation.id) == ["local_new"])
}

@Test func monitorSkipsEventsWrittenBeforeLaunch() {
    let paths = makeHome()
    append(hookLine("UserPromptSubmit", session: "cli-1") + "\n", to: paths.eventsFile)
    let monitor = ClaudeMonitor(paths: paths, index: ClaudeSessionIndex(directory: paths.claudeSessionsDir))
    #expect(monitor.poll().isEmpty)
}

@Test func transcriptTextAndThinkingBecomeOutput() throws {
    let paths = makeHome()
    let transcript = paths.home.appendingPathComponent("t.jsonl")
    write("", to: transcript)
    let monitor = ClaudeMonitor(paths: paths, index: ClaudeSessionIndex(directory: paths.claudeSessionsDir))
    append(#"{"agent":"claude","receivedAt":1796000000,"payload":{"hook_event_name":"UserPromptSubmit","session_id":"cli-1","transcript_path":"\#(transcript.path)"}}"# + "\n", to: paths.eventsFile)
    #expect(monitor.poll().map(\.event.signal) == [.working])
    append([
        #"{"type":"user","timestamp":"2026-11-30T12:00:00.000Z","message":{"content":"hi"}}"#,
        #"{"type":"assistant","timestamp":"2026-11-30T12:00:02.000Z","message":{"content":[{"type":"thinking","thinking":"…"}]}}"#,
        #"{"type":"assistant","isSidechain":true,"timestamp":"2026-11-30T12:00:02.500Z","message":{"content":[{"type":"text","text":"sub"}]}}"#,
        #"{"type":"assistant","timestamp":"2026-11-30T12:00:03.000Z","message":{"content":[{"type":"tool_use","name":"Bash"}]}}"#,
        #"{"type":"assistant","timestamp":"2026-11-30T12:00:04.000Z","message":{"content":[{"type":"text","text":"done"}]}}"#,
    ].joined(separator: "\n") + "\n", to: transcript)
    let out = monitor.poll()
    #expect(out.map(\.event.signal) == [.output, .output])
    #expect(out.first?.event.conversation == ConversationID(agent: .claude, id: "local_aaa"))
}
