import Foundation
import SQLite3
import Testing
@testable import ContextWindowCore

// MARK: Store

private func sqlite(_ url: URL, _ statements: [String]) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    var db: OpaquePointer?
    #expect(sqlite3_open(url.path, &db) == SQLITE_OK)
    for sql in statements { #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK, "\(sql)") }
    sqlite3_close(db)
}

private func stepsDB(_ rows: [(idx: Int, type: Int, status: Int)]) -> URL {
    let url = makeTempDir().appendingPathComponent("c1.db")
    sqlite(url, ["CREATE TABLE steps (idx INTEGER PRIMARY KEY, step_type INTEGER, status INTEGER, data BLOB)"]
        + rows.map { "INSERT INTO steps (idx, step_type, status) VALUES (\($0.idx), \($0.type), \($0.status))" })
    return url
}

@Test func antigravityApprovalWaitInCurrentTurn() {
    // user input, planner, a command waiting for approval
    #expect(AntigravityStore.isWaitingForApproval(conversationDB: stepsDB([(0, 14, 3), (1, 15, 3), (2, 21, 9)])) == true)
    #expect(AntigravityStore.isWaitingForApproval(conversationDB: stepsDB([(0, 14, 3), (1, 15, 3), (2, 21, 2)])) == false)
    // no user-input step at all: the whole conversation counts
    #expect(AntigravityStore.isWaitingForApproval(conversationDB: stepsDB([(0, 21, 9)])) == true)
}

@Test func antigravityOldWaitBeforeLatestPromptIsIgnored() {
    let db = stepsDB([(0, 14, 3), (1, 21, 9), (2, 14, 3), (3, 15, 2)])
    #expect(AntigravityStore.isWaitingForApproval(conversationDB: db) == false)
}

@Test func antigravityStoreMissingOrBrokenFileIsUnknown() {
    let dir = makeTempDir()
    #expect(AntigravityStore.isWaitingForApproval(conversationDB: dir.appendingPathComponent("none.db")) == nil)
    #expect(AntigravityStore.summaries(at: dir.appendingPathComponent("none.db")) == nil)
    let other = dir.appendingPathComponent("other.db")
    sqlite(other, ["CREATE TABLE something (x)"])
    #expect(AntigravityStore.isWaitingForApproval(conversationDB: other) == nil)
}

@Test func antigravitySummariesGiveTitlesAndParents() {
    let url = makeTempDir().appendingPathComponent("conversation_summaries.db")
    sqlite(url, [
        "CREATE TABLE conversation_summaries (conversation_id TEXT PRIMARY KEY, title TEXT, parent_conversation_id TEXT, step_count INTEGER)",
        "INSERT INTO conversation_summaries VALUES ('a', 'Fix the build', NULL, 3)",
        "INSERT INTO conversation_summaries VALUES ('b', 'Search the docs', 'a', 1)",
        "INSERT INTO conversation_summaries VALUES ('c', NULL, '', 0)",
    ])
    let summaries = AntigravityStore.summaries(at: url)
    #expect(summaries?["a"] == AntigravityStore.Summary(title: "Fix the build", parentID: nil))
    #expect(summaries?["b"] == AntigravityStore.Summary(title: "Search the docs", parentID: "a"))
    #expect(summaries?["c"] == AntigravityStore.Summary(title: "", parentID: nil))
}

// MARK: Monitor

private let desktopTranscript = "/Users/me/.gemini/antigravity/brain/x/.system_generated/logs/transcript.jsonl"

private func hook(_ event: String, _ id: String, _ extra: [String: Any] = [:], transcript: String = desktopTranscript) -> String {
    var payload: [String: Any] = ["hookEventName": event, "conversationId": id, "transcriptPath": transcript, "cwd": "/repo"]
    payload.merge(extra) { $1 }
    let data = try! JSONSerialization.data(withJSONObject: ["agent": "antigravity", "receivedAt": 100.0, "payload": payload])
    return String(decoding: data, as: UTF8.self) + "\n"
}

private final class Fixture {
    let paths = Paths(home: makeTempDir())
    var clock = Date(timeIntervalSince1970: 1000)
    var summaries: [String: AntigravityStore.Summary] = [:]
    var waiting: [String: Bool] = [:]
    lazy var monitor = AntigravityMonitor(paths: paths, startAtEnd: false, now: { [unowned self] in clock },
                                          summaries: { [unowned self] in summaries },
                                          waitingForApproval: { [unowned self] in waiting[$0] })
    init() { write("", to: paths.eventsFile) }
    func add(_ line: String) { append(line, to: paths.eventsFile) }
    func poll() -> [(String, AgentSignal, String)] {
        monitor.poll().map { ($0.event.conversation.id, $0.event.signal, $0.info.title) }
    }
}

private func signals(_ items: [(String, AgentSignal, String)]) -> [AgentSignal] { items.map(\.1) }

@Test func antigravityTurnRunsFromPromptToStop() {
    let f = Fixture()
    f.summaries = ["c1": .init(title: "Fix the build", parentID: nil)]
    f.add(hook("PreInvocation", "c1"))
    f.add(hook("PostToolUse", "c1"))
    f.add(hook("PreInvocation", "c1", ["invocationNum": 1]))
    let first = f.poll()
    #expect(signals(first) == [.working, .toolUse, .activity])
    #expect(first.allSatisfy { $0.0 == "c1" && $0.2 == "Fix the build" })
    f.add(hook("Stop", "c1", ["terminationReason": "NO_TOOL_CALL"]))
    #expect(signals(f.poll()) == [.done])
}

@Test func antigravityBackgroundTasksKeepTheTurnGoing() {
    let f = Fixture()
    f.add(hook("PreInvocation", "c1"))
    f.add(hook("Stop", "c1", ["fullyIdle": false]))
    #expect(signals(f.poll()) == [.working, .activity])
    f.add(hook("Stop", "c1", ["fullyIdle": true]))
    #expect(signals(f.poll()) == [.done])
}

@Test func antigravityCLIAndIDEConversationsAreIgnored() {
    let f = Fixture()
    f.add(hook("PreInvocation", "cli", transcript: "/Users/me/.gemini/antigravity-cli/brain/cli/t.jsonl"))
    f.add(hook("PreInvocation", "ide", transcript: "/Users/me/.gemini/antigravity-ide/brain/ide/t.jsonl"))
    #expect(f.poll().isEmpty)
}

@Test func antigravitySubagentsGetNoRowAndLateOnesAreRetired() {
    let f = Fixture()
    f.summaries = ["sub": .init(title: "Helper", parentID: "c1")]
    f.add(hook("PreInvocation", "sub"))
    #expect(f.poll().isEmpty)

    // A subagent reported before its summary named its parent is taken back once it does.
    f.add(hook("PreInvocation", "late"))
    #expect(signals(f.poll()) == [.working])
    f.clock += 10
    f.summaries["late"] = .init(title: "Helper 2", parentID: "c1")
    f.add(hook("PostToolUse", "late"))
    #expect(f.poll().isEmpty)
    #expect(f.monitor.takeRetired() == [ConversationID(agent: .antigravity, id: "late")])
    #expect(f.monitor.takeRetired().isEmpty)
}

@Test func antigravityApprovalWaitNeedsYouThenWorkingAgain() {
    let f = Fixture()
    f.add(hook("PreInvocation", "c1"))
    #expect(signals(f.poll()) == [.working])
    f.waiting["c1"] = true
    f.clock += 0.5
    #expect(f.poll().isEmpty)  // checked at most once a second
    f.clock += 1
    #expect(signals(f.poll()) == [.needsYou])
    f.clock += 1
    #expect(f.poll().isEmpty)  // still waiting: no repeat
    f.waiting["c1"] = false
    f.clock += 1
    #expect(signals(f.poll()) == [.activity])
    // After the turn stops it is no longer checked.
    f.add(hook("Stop", "c1"))
    #expect(signals(f.poll()) == [.done])
    f.waiting["c1"] = true
    f.clock += 5
    #expect(f.poll().isEmpty)
}

@Test func antigravityUnreadableConversationIsNotReportedAsWaiting() {
    let f = Fixture()
    f.add(hook("PreInvocation", "c1"))
    _ = f.poll()
    f.clock += 2
    #expect(f.poll().isEmpty)  // waiting unknown (nil)
}

@Test func antigravityTitlesComeFromSummaries() {
    let f = Fixture()
    f.summaries = ["c1": .init(title: "Fix the build", parentID: nil), "c2": .init(title: "", parentID: nil)]
    f.add(hook("PreInvocation", "c1"))
    _ = f.poll()
    #expect(f.monitor.titles == ["c1": "Fix the build"])
}

// MARK: Focus

private let titles = ["a": "Review Notion Documentation", "b": "Fix the build", "c": "Review Notion Documents too"]

@Test func antigravityFocusMatchesExactTitles() {
    #expect(AntigravityFocus.conversation(windowTitle: "Fix the build", titles: titles) == "b")
    #expect(AntigravityFocus.conversation(windowTitle: " Fix the build ", titles: titles) == "b")
    #expect(AntigravityFocus.conversation(windowTitle: "Something else", titles: titles) == nil)
}

@Test func antigravityFocusMatchesCutTitles() {
    #expect(AntigravityFocus.conversation(windowTitle: "Review Notion Documentati...", titles: titles) == "a")
    #expect(AntigravityFocus.conversation(windowTitle: "Review Notion Documentati…", titles: titles) == "a")
    // a stem that fits two conversations is unknown, not a guess
    #expect(AntigravityFocus.conversation(windowTitle: "Review Notion Docume...", titles: titles) == nil)
    #expect(AntigravityFocus.conversation(windowTitle: "...", titles: titles) == nil)
    // a space before the dots, and a cut title that is the whole title
    #expect(AntigravityFocus.conversation(windowTitle: "Fix the bu ...", titles: titles) == "b")
    #expect(AntigravityFocus.conversation(windowTitle: "Fix the build ...", titles: titles) == "b")
}

@Test func antigravityFocusAppScreensAndUnknown() {
    #expect(AntigravityFocus.conversation(windowTitle: "Antigravity", titles: titles) == StayCheck.noThread)
    #expect(AntigravityFocus.conversation(windowTitle: "", titles: titles) == StayCheck.noThread)
    #expect(AntigravityFocus.conversation(windowTitle: nil, titles: titles) == nil)
    let twins = ["x": "Same", "y": "Same"]
    #expect(AntigravityFocus.conversation(windowTitle: "Same", titles: twins) == nil)
}

// MARK: Staying and switching

private let agA = ConversationID(agent: .antigravity, id: "a")
private let antigravityApp = "com.google.antigravity"

private func busy(_ ids: [ConversationID]) -> ConversationQueue {
    var q = ConversationQueue()
    for id in ids { q.apply(AgentEvent(conversation: id, signal: .working, at: Date())) }
    return q
}

@Test func antigravityIsAnAgentApp() {
    #expect(StayCheck.isAgentApp(antigravityApp))
    #expect(DeepLinker.bundleID(for: .antigravity) == antigravityApp)
}

@Test func antigravityStayingFollowsTheOpenConversation() {
    #expect(StayCheck.stayed(working: [agA], frontmostBundleID: antigravityApp, focusedClaudeSession: nil, focusedAntigravity: "a"))
    #expect(!StayCheck.stayed(working: [agA], frontmostBundleID: antigravityApp, focusedClaudeSession: nil, focusedAntigravity: "b"))
    // unknown focus: Antigravity in front is enough
    #expect(StayCheck.stayed(working: [agA], frontmostBundleID: antigravityApp, focusedClaudeSession: nil))
    #expect(!StayCheck.stayed(working: [agA], frontmostBundleID: "com.google.Chrome", focusedClaudeSession: nil, focusedAntigravity: "a"))
}

@Test func antigravitySwitchingAway() {
    #expect(StayCheck.switchedAway(in: busy([agA]), frontmostBundleID: antigravityApp, focusedClaudeSession: nil, focusedAntigravity: "b"))
    #expect(!StayCheck.switchedAway(in: busy([agA]), frontmostBundleID: antigravityApp, focusedClaudeSession: nil, focusedAntigravity: "a"))
    #expect(!StayCheck.switchedAway(in: busy([agA]), frontmostBundleID: antigravityApp, focusedClaudeSession: nil))
    #expect(StayCheck.switchedAway(in: busy([]), frontmostBundleID: antigravityApp, focusedClaudeSession: nil))
}

@Test func antigravityReadingADoneConversationCountsAsSeen() {
    var q = busy([agA])
    q.apply(AgentEvent(conversation: agA, signal: .done, at: Date()))
    #expect(StayCheck.seen(in: q, frontmostBundleID: antigravityApp, focusedClaudeSession: nil, focusedAntigravity: "a", panelVisible: false) == [agA])
    #expect(StayCheck.seen(in: q, frontmostBundleID: antigravityApp, focusedClaudeSession: nil, focusedAntigravity: StayCheck.noThread, panelVisible: false).isEmpty)
    #expect(StayCheck.seen(in: q, frontmostBundleID: antigravityApp, focusedClaudeSession: nil, panelVisible: false).isEmpty)
}

// MARK: Welcome

@Test func welcomeShowsAntigravityOnlyWhenFound() {
    let none = Welcome.rows(SetupFacts(claudeFound: true, connected: false, codexFound: false, cloudOn: false))
    #expect(!none.map(\.kind).contains(.antigravity))
    let found = Welcome.rows(SetupFacts(claudeFound: true, connected: false, codexFound: false, cloudOn: false, antigravityFound: true))
    #expect(found.map(\.kind) == [.claude, .codex, .antigravity, .cloud])
    let row = found[2]
    #expect(row.status == .todo && row.action == "Connect…" && row.detail.contains("~/.gemini/config/hooks.json"))
    let connected = Welcome.rows(SetupFacts(claudeFound: true, connected: true, codexFound: false, cloudOn: false,
                                            antigravityFound: true, antigravityConnected: true))
    #expect(connected[2].status == .done && connected[2].action == nil)
}
