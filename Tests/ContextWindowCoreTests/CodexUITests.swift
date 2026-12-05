import Foundation
import Testing
@testable import ContextWindowCore

private func fixture() throws -> [UINode] {
    let url = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appendingPathComponent("codex-ui-snapshot.txt")
    return UINode.parseProbeText(try String(contentsOf: url, encoding: .utf8))
}

// Parsing

@Test func codexSidebarRowsWithWorkingStatus() throws {
    let state = CodexUIParser.parse(try fixture())
    #expect(state.threads == [
        .init(title: "Review changes", working: true),     // listed twice; working wins
        .init(title: "Check project status", working: false),
    ])
}

@Test func codexOpenThreadFromWindowTitleAndStop() throws {
    let state = CodexUIParser.parse(try fixture())
    #expect(state.openTitle == "Review changes")
    #expect(state.openStopVisible)
}

@Test func codexDefaultWindowTitleIsNoThread() {
    let nodes = [UINode(depth: 0, role: "AXWindow", subrole: "AXStandardWindow", title: "ChatGPT")]
    #expect(CodexUIParser.parse(nodes).openTitle == nil)
}

@Test func codexSidebarRowIndicesPointAtTheRowButton() throws {
    let nodes = try fixture()
    let rows = CodexUIParser.rowButtons(nodes)
    #expect(rows["Review changes"].map { nodes[$0].role } == "AXButton")
    #expect(rows["Suggested next actions"] == nil)
}

// Tracking cloud tasks (local Codex threads keep their session logs)

private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 10_000_000 + s) }
private func rows(_ items: [(String, Bool)]) -> CodexUIState {
    var s = CodexUIState()
    s.threads = items.map { .init(title: $0.0, working: $0.1) }
    return s
}
private func signals(_ out: [(event: AgentEvent, info: ConversationInfo)]) -> [String] {
    out.map { "\($0.event.conversation.id):\($0.event.signal)" }
}

@Test func codexCloudTaskWorkingNeedsConfirmationThenDone() {
    let tracker = CodexUITracker()
    #expect(signals(tracker.update(rows([("Review", true)]), localTitles: [], now: t(0))).isEmpty)
    #expect(signals(tracker.update(rows([("Review", true)]), localTitles: [], now: t(3))) == ["title:Review:working"])
    #expect(signals(tracker.update(rows([("Review", false)]), localTitles: [], now: t(9))) == ["title:Review:done"])
}

@Test func codexWorkingBlipIsIgnored() {
    let tracker = CodexUITracker()
    _ = tracker.update(rows([("Review", true)]), localTitles: [], now: t(0))
    #expect(signals(tracker.update(rows([("Review", false)]), localTitles: [], now: t(1))).isEmpty)
}

@Test func codexRenamedOrVanishedRowIsNotDone() {
    let tracker = CodexUITracker()
    _ = tracker.update(rows([("hi mabel", true)]), localTitles: [], now: t(0))
    _ = tracker.update(rows([("hi mabel", true)]), localTitles: [], now: t(3))
    // Codex renamed the thread mid-run: the old title vanishes, the new one is working.
    #expect(signals(tracker.update(rows([("Review changes", true)]), localTitles: [], now: t(4))).isEmpty)
    #expect(signals(tracker.update(rows([("Review changes", true)]), localTitles: [], now: t(7))) == ["title:Review changes:working"])
}

@Test func codexLocalThreadsAreLeftToSessionLogs() {
    let tracker = CodexUITracker()
    _ = tracker.update(rows([("Check project status", true)]), localTitles: ["Check project status"], now: t(0))
    #expect(signals(tracker.update(rows([("Check project status", true)]), localTitles: ["Check project status"], now: t(3))).isEmpty)
}

// Which Codex thread is open, for "you stayed" / "you switched away"

@Test func codexTitleIndexResolvesTitleToId() {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cw-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent("session_index.jsonl")
    try? Data(#"""
    {"id":"t-old","thread_name":"Trip","updated_at":"x"}
    {"id":"t-new","thread_name":"Trip","updated_at":"y"}
    """#.utf8).write(to: url)
    let index = CodexTitleIndex(url: url)
    index.refresh()
    #expect(index.id(forTitle: "Trip") == "t-new")
    #expect(index.allTitles == ["Trip"])
}

@Test func codexStayingFollowsTheOpenThread() {
    let a = ConversationID(agent: .codex, id: "t-a")
    let codex = "com.openai.codex"
    #expect(StayCheck.isStaying(a, frontmostBundleID: codex, focusedClaudeSession: nil, focusedCodexThread: "t-a"))
    #expect(!StayCheck.isStaying(a, frontmostBundleID: codex, focusedClaudeSession: nil, focusedCodexThread: "title:Other"))
    #expect(StayCheck.isStaying(a, frontmostBundleID: codex, focusedClaudeSession: nil, focusedCodexThread: nil))  // unknown → app level
}

@Test func codexSwitchingToAnotherThreadIsSwitchedAway() {
    var q = ConversationQueue()
    q.apply(AgentEvent(conversation: ConversationID(agent: .codex, id: "t-a"), signal: .working, at: Date()))
    #expect(StayCheck.switchedAway(in: q, frontmostBundleID: "com.openai.codex", focusedClaudeSession: nil, focusedCodexThread: "title:Other"))
    #expect(!StayCheck.switchedAway(in: q, frontmostBundleID: "com.openai.codex", focusedClaudeSession: nil, focusedCodexThread: "t-a"))
}

@Test func codexCloudTasksHaveNoDeepLink() {
    #expect(DeepLinker.url(for: ConversationID(agent: .codex, id: "title:Review")) == nil)
}
