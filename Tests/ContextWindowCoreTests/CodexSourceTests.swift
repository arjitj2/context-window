import Foundation
import Testing
@testable import ContextWindowCore

private func fixture(_ name: String) -> URL {
    Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appendingPathComponent("codex/\(name)")
}
private func lines(_ name: String) -> [String] {
    try! String(contentsOf: fixture(name), encoding: .utf8).split(separator: "\n").map(String.init)
}
/// Noon local time on 2026-11-30.
private let noon: Date = {
    var c = DateComponents(); c.year = 2026; c.month = 11; c.day = 30; c.hour = 12
    return Calendar.current.date(from: c)!
}()
private func dayDir(_ paths: Paths, _ ymd: String) -> URL { paths.codexSessionsDir.appendingPathComponent(ymd) }
private func makeMonitor(_ paths: Paths) -> CodexMonitor {
    write(try! String(contentsOf: fixture("session_index.jsonl"), encoding: .utf8), to: paths.codexSessionIndex)
    return CodexMonitor(paths: paths, titles: CodexTitleIndex(url: paths.codexSessionIndex), now: { noon })
}

@Test func mapsEventTypes() {
    let signals = lines("rollout-a.jsonl").compactMap { CodexLogParser.signal(fromLine: $0)?.0 }
    #expect(signals == [.working, .output, .needsYou, .activity, .done])  // the reasoning line is output
    let done = CodexLogParser.signal(fromLine: lines("rollout-a.jsonl")[5])
    #expect(done?.1 == Date(timeIntervalSince1970: 1_796_040_005.5))
}

@Test func parsesMetaAndDesktopFilter() throws {
    let meta = try #require(CodexLogParser.meta(fromLine: lines("rollout-a.jsonl")[0]))
    #expect(meta == CodexSessionMeta(id: "t-1", originator: "Codex Desktop", cwd: "/tmp/trip"))
    #expect(CodexLogParser.isDesktop(meta))
    let exec = try #require(CodexLogParser.meta(fromLine: lines("rollout-exec.jsonl")[0]))
    #expect(!CodexLogParser.isDesktop(exec))
    #expect(CodexLogParser.isDesktop(CodexSessionMeta(id: "x", originator: "codex_work_desktop", cwd: nil)))
}

@Test func titleIndexLastWins() {
    let index = CodexTitleIndex(url: fixture("session_index.jsonl"))
    index.refresh()
    #expect(index.title(for: "t-1") == "Trip brief")
    #expect(index.title(for: "nope") == nil)
}

@Test func monitorPicksUpNewFileAndNewDay() throws {
    let paths = Paths(home: makeTempDir())
    let monitor = makeMonitor(paths)
    #expect(monitor.poll().isEmpty)
    let file = dayDir(paths, "2026/11/30").appendingPathComponent("rollout-a.jsonl")
    write(lines("rollout-a.jsonl").prefix(2).joined(separator: "\n") + "\n", to: file)
    let out = monitor.poll()
    let item = try #require(out.first)
    #expect(out.count == 1)
    #expect(item.event.conversation == ConversationID(agent: .codex, id: "t-1"))
    #expect(item.event.signal == .working)
    #expect(item.info == ConversationInfo(title: "Trip brief", folder: "/tmp/trip"))
    #expect(URL(fileURLWithPath: item.logPath).resolvingSymlinksInPath() == file.resolvingSymlinksInPath())
}

@Test func monitorScansYesterday() {
    let paths = Paths(home: makeTempDir())
    let monitor = makeMonitor(paths)
    _ = monitor.poll()
    write(lines("rollout-a.jsonl").prefix(2).joined(separator: "\n") + "\n",
          to: dayDir(paths, "2026/11/29").appendingPathComponent("late.jsonl"))
    #expect(monitor.poll().map(\.event.signal) == [.working])
}

@Test func monitorSkipsHistoryOfPreexistingFiles() {
    let paths = Paths(home: makeTempDir())
    let file = dayDir(paths, "2026/11/30").appendingPathComponent("rollout-a.jsonl")
    write(lines("rollout-a.jsonl").prefix(2).joined(separator: "\n") + "\n", to: file)
    let monitor = makeMonitor(paths)
    #expect(monitor.poll().isEmpty)
    append(lines("rollout-a.jsonl")[5] + "\n", to: file)
    #expect(monitor.poll().map(\.event.signal) == [.done])
}

@Test func monitorIgnoresNonDesktopSessions() {
    let paths = Paths(home: makeTempDir())
    let monitor = makeMonitor(paths)
    _ = monitor.poll()
    write(lines("rollout-exec.jsonl").joined(separator: "\n") + "\n",
          to: dayDir(paths, "2026/11/30").appendingPathComponent("exec.jsonl"))
    #expect(monitor.poll().isEmpty)
}

@Test func monitorIgnoresSubagentSessions() throws {
    // Subagents run inside a parent thread's turn; they have no title of their own and no row in the sidebar.
    let meta = try #require(CodexLogParser.meta(fromLine: lines("rollout-subagent.jsonl")[0]))
    #expect(meta.isSubagent)
    #expect(try #require(CodexLogParser.meta(fromLine: lines("rollout-a.jsonl")[0])).isSubagent == false)
    let paths = Paths(home: makeTempDir())
    let monitor = makeMonitor(paths)
    _ = monitor.poll()
    write(lines("rollout-subagent.jsonl").joined(separator: "\n") + "\n",
          to: dayDir(paths, "2026/11/30").appendingPathComponent("sub.jsonl"))
    #expect(monitor.poll().isEmpty)
}

@Test func codexAssistantOutputIsOutput() {
    let reasoning = #"{"timestamp":"2026-11-30T12:00:01.000Z","type":"response_item","payload":{"type":"reasoning"}}"#
    let message = #"{"timestamp":"2026-11-30T12:00:01.000Z","type":"response_item","payload":{"type":"message","role":"assistant"}}"#
    let userMessage = #"{"timestamp":"2026-11-30T12:00:01.000Z","type":"response_item","payload":{"type":"message","role":"user"}}"#
    #expect(CodexLogParser.signal(fromLine: reasoning)?.0 == .output)
    #expect(CodexLogParser.signal(fromLine: message)?.0 == .output)
    #expect(CodexLogParser.signal(fromLine: userMessage) == nil)
}
