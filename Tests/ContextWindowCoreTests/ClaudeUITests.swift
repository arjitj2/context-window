import Foundation
import Testing
@testable import ContextWindowCore

private func fixtureNodes() throws -> [UINode] {
    let url = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appendingPathComponent("claude-ui-snapshot.txt")
    return UINode.parseProbeText(try String(contentsOf: url, encoding: .utf8))
}

// MARK: Parsing

@Test func probeTextBecomesNodesWithDepth() throws {
    let nodes = try fixtureNodes()
    let link = try #require(nodes.first { $0.role == "AXLink" })
    #expect(link.title == "Fix login flow")
    #expect(link.depth == 3)
    #expect(nodes.contains { $0.role == "AXGroup" && $0.subrole == "AXDocumentArticle" && $0.title == "Currently streaming message" })
}

@Test func sidebarThreadsCarryIdsTitlesAndStatus() throws {
    let state = ClaudeUIParser.parse(try fixtureNodes())
    #expect(state.threads == [
        .init(key: "local_aaaa-1111", title: "Fix login flow", status: .idle),
        .init(key: "session_01CLOUDB", title: "Usage spike", status: .running),
        .init(key: "session_01CLOUDC", title: "Onboarding progress", status: .unread),
        .init(key: "session_01CLOUDD", title: "Deploy check", status: .needsInput),
        .init(key: "title:Storage redesign", title: "Storage redesign", status: .idle, isSideSession: true),
    ])
}

@Test func openThreadSignals() throws {
    let state = ClaudeUIParser.parse(try fixtureNodes())
    #expect(state.openTitle == "Usage spike")
    #expect(state.openStopVisible)
    #expect(state.openStreaming)
    #expect(state.openStepRunning)
}

@Test func emptyTreeIsEmptyState() {
    #expect(ClaudeUIParser.parse([]) == ClaudeUIState())
}

// MARK: UI states → agent events

private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 9_000_000 + s) }
private func thread(_ key: String, _ status: ClaudeUIState.Status) -> ClaudeUIState.Thread {
    .init(key: key, title: "T \(key)", status: status)
}
private func state(_ threads: [ClaudeUIState.Thread], stop: Bool = false, streaming: Bool = false, step: Bool = false) -> ClaudeUIState {
    var s = ClaudeUIState()
    s.threads = threads
    s.openStopVisible = stop
    s.openStreaming = streaming
    s.openStepRunning = step
    return s
}
private func signals(_ out: [(event: AgentEvent, info: ConversationInfo)]) -> [String] {
    out.map { "\($0.event.conversation.id):\($0.event.signal)" }
}
/// Only the open-thread writing/quiet signals.
private func phases(_ out: [(event: AgentEvent, info: ConversationInfo)]) -> [String] {
    signals(out).filter { $0.hasSuffix(":output") || $0.hasSuffix(":toolUse") }
}

@Test func cloudThreadTransitionsBecomeEvents() {
    let tracker = ClaudeUITracker()
    #expect(signals(tracker.update(state([thread("session_B", .idle)]), focusedSession: nil, now: t(0))).isEmpty)
    #expect(signals(tracker.update(state([thread("session_B", .running)]), focusedSession: nil, now: t(1))).isEmpty)  // not confirmed yet
    #expect(signals(tracker.update(state([thread("session_B", .running)]), focusedSession: nil, now: t(1.5))) == [])
    #expect(signals(tracker.update(state([thread("session_B", .running)]), focusedSession: nil, now: t(4))) == ["session_B:working"])
    #expect(signals(tracker.update(state([thread("session_B", .needsInput)]), focusedSession: nil, now: t(2))) == ["session_B:needsYou"])
    #expect(signals(tracker.update(state([thread("session_B", .running)]), focusedSession: nil, now: t(3))) == ["session_B:activity"])
    #expect(signals(tracker.update(state([thread("session_B", .unread)]), focusedSession: nil, now: t(4))) == ["session_B:done"])
}

@Test func openCloudThreadFinishingWhileViewedIsDone() {
    let tracker = ClaudeUITracker()
    _ = tracker.update(state([thread("session_B", .running)]), focusedSession: "session_B", now: t(0))
    _ = tracker.update(state([thread("session_B", .running)]), focusedSession: "session_B", now: t(3))
    #expect(signals(tracker.update(state([thread("session_B", .idle)]), focusedSession: "session_B", now: t(5))) == ["session_B:done"])
}

@Test func runningAtFirstSightIsWorkingButOldUnreadIsNot() {
    let tracker = ClaudeUITracker()
    _ = tracker.update(state([thread("session_B", .running), thread("session_C", .unread)]), focusedSession: nil, now: t(0))
    let out = tracker.update(state([thread("session_B", .running), thread("session_C", .unread)]), focusedSession: nil, now: t(3))
    #expect(signals(out) == ["session_B:working"])
    #expect(out.first?.info.title == "T session_B")
}

@Test func localThreadsAreLeftToHooks() {
    let tracker = ClaudeUITracker()
    _ = tracker.update(state([thread("local_a", .idle)]), focusedSession: nil, now: t(0))
    #expect(signals(tracker.update(state([thread("local_a", .running)]), focusedSession: nil, now: t(1))).isEmpty)
}

@Test func openThreadWritingAndQuietPhases() {
    let tracker = ClaudeUITracker()
    let threads = [thread("session_B", .running)]
    _ = tracker.update(state(threads, stop: true), focusedSession: "session_B", now: t(0))
    #expect(phases(tracker.update(state(threads, stop: true, streaming: true), focusedSession: "session_B", now: t(2))) == ["session_B:output"])
    #expect(phases(tracker.update(state(threads, stop: true, step: true), focusedSession: "session_B", now: t(6))) == ["session_B:toolUse"])
    #expect(phases(tracker.update(state(threads, stop: true, step: true), focusedSession: "session_B", now: t(7))).isEmpty)
}

@Test func openLocalThreadAlsoGetsWritingSignals() {
    let tracker = ClaudeUITracker()
    let threads = [thread("local_a", .running)]
    _ = tracker.update(state(threads, stop: true), focusedSession: "local_a", now: t(0))
    #expect(phases(tracker.update(state(threads, stop: true, streaming: true), focusedSession: "local_a", now: t(2))) == ["local_a:output"])
}

// MARK: Deep links for cloud threads

@Test func cloudThreadsDeepLinkBySessionId() {
    #expect(DeepLinker.url(for: ConversationID(agent: .claude, id: "session_01ABC"))?.absoluteString == "claude://code/session_01ABC")
    #expect(DeepLinker.url(for: ConversationID(agent: .claude, id: "title:Storage redesign")) == nil)
}

@Test func streamingWithARunningStepIsQuietWork() {
    // Claude keeps "Currently streaming message" up for the whole turn, tools included.
    let tracker = ClaudeUITracker()
    let threads = [thread("session_B", .running)]
    _ = tracker.update(state(threads, stop: true, streaming: true), focusedSession: "session_B", now: t(0))
    #expect(phases(tracker.update(state(threads, stop: true, streaming: true, step: true), focusedSession: "session_B", now: t(3))) == ["session_B:toolUse"])
    #expect(phases(tracker.update(state(threads, stop: true, streaming: true), focusedSession: "session_B", now: t(6))) == ["session_B:output"])
}

// Debounce and id learning (from the second real probe)

@Test func runningBlipCreatesNothing() {
    let tracker = ClaudeUITracker()
    _ = tracker.update(state([thread("session_B", .idle)]), focusedSession: nil, now: t(0))
    #expect(signals(tracker.update(state([thread("session_B", .running)]), focusedSession: nil, now: t(1))).isEmpty)
    #expect(signals(tracker.update(state([thread("session_B", .idle)]), focusedSession: nil, now: t(2.5))).isEmpty)
    #expect(signals(tracker.update(state([thread("session_B", .unread)]), focusedSession: nil, now: t(4))).isEmpty)
}

@Test func confirmedWorkingStartsWhenRunningFirstAppeared() {
    let tracker = ClaudeUITracker()
    _ = tracker.update(state([thread("session_B", .running)]), focusedSession: nil, now: t(10))
    let out = tracker.update(state([thread("session_B", .running)]), focusedSession: nil, now: t(13))
    #expect(out.first?.event.at == t(10))
}

private func titled(_ title: String, _ status: ClaudeUIState.Status) -> ClaudeUIState.Thread {
    .init(key: "title:\(title)", title: title, status: status)
}
private func open(_ title: String, _ threads: [ClaudeUIState.Thread]) -> ClaudeUIState {
    var s = state(threads)
    s.openTitle = title
    return s
}

@Test func titleOnlyThreadsUseTheIdLearnedWhenOpened() {
    let tracker = ClaudeUITracker()
    let rows = [titled("LinkedIn gaps", .idle)]
    _ = tracker.update(open("LinkedIn gaps", rows), focusedSession: "session_LI", now: t(0))
    _ = tracker.update(open("LinkedIn gaps", rows), focusedSession: "session_LI", now: t(1))   // stable twice → learned
    _ = tracker.update(open("LinkedIn gaps", [titled("LinkedIn gaps", .running)]), focusedSession: "session_LI", now: t(2))
    let out = tracker.update(open("LinkedIn gaps", [titled("LinkedIn gaps", .running)]), focusedSession: "session_LI", now: t(5))
    #expect(signals(out) == ["session_LI:working"])
}

@Test func laggingFocusLogDoesNotMislabelAThread() {
    let tracker = ClaudeUITracker()
    // The UI already shows "New thread" but Claude's log still names the previous one for one read.
    _ = tracker.update(open("New thread", [titled("New thread", .idle)]), focusedSession: "session_OLD", now: t(0))
    _ = tracker.update(open("New thread", [titled("New thread", .idle)]), focusedSession: "session_NEW", now: t(1))
    _ = tracker.update(open("New thread", [titled("New thread", .idle)]), focusedSession: "session_NEW", now: t(2))
    _ = tracker.update(open("New thread", [titled("New thread", .running)]), focusedSession: "session_NEW", now: t(3))
    #expect(signals(tracker.update(open("New thread", [titled("New thread", .running)]), focusedSession: "session_NEW", now: t(6))) == ["session_NEW:working"])
}

@Test func openLocalThreadWithoutIdIsLeftToHooks() {
    let tracker = ClaudeUITracker()
    let rows = [titled("Desktop game", .idle)]
    _ = tracker.update(open("Desktop game", rows), focusedSession: "local_me", now: t(0))
    _ = tracker.update(open("Desktop game", rows), focusedSession: "local_me", now: t(1))
    _ = tracker.update(open("Desktop game", [titled("Desktop game", .running)]), focusedSession: "local_me", now: t(2))
    let out = tracker.update(open("Desktop game", [titled("Desktop game", .running)]), focusedSession: "local_me", now: t(5))
    #expect(!signals(out).contains { $0.hasSuffix("working") })
}

// A local thread whose sidebar row has no id must not become a second "cloud" entry.

@Test func titleOnlyRowMatchingALocalSessionIsLeftToHooks() {
    let tracker = ClaudeUITracker()
    let local: (String) -> String? = { $0 == "Desktop LLM waiting game app" ? "local_a5cc" : nil }
    let row = titled("Desktop LLM waiting game app", .running)
    _ = tracker.update(state([row]), focusedSession: nil, now: t(0), localIDForTitle: local)
    let out = tracker.update(state([row]), focusedSession: nil, now: t(5), localIDForTitle: local)
    #expect(signals(out).isEmpty)
    let done = tracker.update(state([titled("Desktop LLM waiting game app", .unread)]), focusedSession: nil, now: t(9), localIDForTitle: local)
    #expect(signals(done).isEmpty)
}

@Test func indexFindsLocalSessionByTitle() {
    let dir = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appendingPathComponent("claude-code-sessions")
    let index = ClaudeSessionIndex(directory: dir)
    index.refresh()
    #expect(index.localID(forTitle: "Fix login") == "local_aaa")
    #expect(index.localID(forTitle: "Nope") == nil)
}

// When the open thread's title can't be read, an unknown session id from Claude's log must not
// become a second, untitled "Claude" row that sits at "working" forever.

@Test func unreadableOpenTitleWithUnknownIdMakesNoUntitledRow() {
    let tracker = ClaudeUITracker()
    let rows = [titled("Outbound recruiting", .running)]
    var seen: [String] = []
    seen += signals(tracker.update(state(rows, stop: true, streaming: true), focusedSession: "session_UNKNOWN", now: t(0)))
    seen += signals(tracker.update(state(rows, stop: true, step: true), focusedSession: "session_UNKNOWN", now: t(2)))
    seen += signals(tracker.update(state(rows, stop: true, streaming: true), focusedSession: "session_UNKNOWN", now: t(4)))
    #expect(!seen.contains { $0.hasPrefix("session_UNKNOWN:") })
}

@Test func unreadableOpenTitleStillSignalsAThreadAlreadyKnownById() {
    let tracker = ClaudeUITracker()
    let rows = [titled("LinkedIn gaps", .running)]
    _ = tracker.update(open("LinkedIn gaps", rows), focusedSession: "session_LI", now: t(0))
    _ = tracker.update(open("LinkedIn gaps", rows), focusedSession: "session_LI", now: t(1))   // learned
    _ = tracker.update(state(rows, stop: true), focusedSession: "session_LI", now: t(2))         // title unreadable
    #expect(phases(tracker.update(state(rows, stop: true, streaming: true), focusedSession: "session_LI", now: t(3))) == ["session_LI:output"])
}

// A brand-new local thread can reach the sidebar before its session record has its title, so for a moment
// it looks like a cloud thread. Once the title matches a local session, the "cloud" entry is retired:
// otherwise it stays "working" forever beside the real (hook-driven) row.

@Test func titleRowLaterFoundLocalIsRetired() {
    let tracker = ClaudeUITracker()
    var known: String? = nil
    let local: (String) -> String? = { $0 == "Human-agent loop" ? known : nil }
    let row = titled("Human-agent loop", .running)
    _ = tracker.update(state([row]), focusedSession: nil, now: t(0), localIDForTitle: local)
    #expect(signals(tracker.update(state([row]), focusedSession: nil, now: t(4), localIDForTitle: local)) == ["title:Human-agent loop:working"])
    #expect(tracker.takeRetired().isEmpty)

    known = "local_new"   // the session record now carries the title
    #expect(signals(tracker.update(state([row]), focusedSession: nil, now: t(6), localIDForTitle: local)).isEmpty)
    #expect(tracker.takeRetired() == ["title:Human-agent loop"])
    #expect(tracker.takeRetired().isEmpty)   // reported once
    #expect(signals(tracker.update(state([titled("Human-agent loop", .unread)]), focusedSession: nil, now: t(9), localIDForTitle: local)).isEmpty)
}

// Claude's 2026-12-03 update reordered the title heading's classes and dropped `-ms-1` from the step
// button's. Classes are matched as a set, so the order and extra classes don't matter.

@Test func openThreadSignalsSurviveReorderedClasses() {
    let nodes = [
        UINode(depth: 0, role: "AXHeading", title: "Desktop LLM waiting game app",
               cls: "box-content flex min-w-[32px] items-center group-data-[pills-compact]/lead:min-w-[8px] px-2"),
        UINode(depth: 0, role: "AXButton", title: "Running the tests running",
               cls: "cds-reset inline-flex h-[1lh] shrink-0 items-center self-start border-0"),
    ]
    let state = ClaudeUIParser.parse(nodes)
    #expect(state.openTitle == "Desktop LLM waiting game app")
    #expect(state.openStepRunning)
}

@Test func classMatchingNeedsEveryClassAsAWholeName() {
    #expect(ClaudeUIParser.hasClasses("a flex b items-center min-w-[32px]", ClaudeUIParser.headingClasses))
    #expect(!ClaudeUIParser.hasClasses("flex items-center", ClaudeUIParser.headingClasses))
    #expect(!ClaudeUIParser.hasClasses("flexbox items-center min-w-[32px]", ClaudeUIParser.headingClasses))
    #expect(!ClaudeUIParser.hasClasses(nil, ClaudeUIParser.headingClasses))
}

// MARK: The sidebar rows of Claude 20.10192 (`sb-row-main`, seen 2026-12-30)

/// One sidebar row as that version lays it out: a link, a label group, then the title and its details as texts.
private func sidebarRow(_ texts: [String], dom: String = "_r_51_") -> [UINode] {
    [UINode(depth: 0, role: "AXLink", title: texts.joined(separator: " "), dom: "_r_50_", cls: "sb-row-main hit-row-main"),
     UINode(depth: 1, role: "AXGroup", dom: dom, cls: "block min-w-0 overflow-x-clip")]
        + texts.map { UINode(depth: 2, role: "AXStaticText", value: $0) }
}

@Test func currentSidebarRowsCarryIdsTitlesAndStatus() {
    let nodes = sidebarRow(["Rework plan", "Awaiting input", "webapp"], dom: "_r_3s_session_01CLOUDA")
        + sidebarRow(["Usage spike", "Running"])
        + sidebarRow(["Market notes", "webapp · Merged"])
        + sidebarRow(["Data model"])
    #expect(ClaudeUIParser.parse(nodes).threads == [
        .init(key: "session_01CLOUDA", title: "Rework plan", status: .needsInput),
        .init(key: "title:Usage spike", title: "Usage spike", status: .running),
        .init(key: "title:Market notes", title: "Market notes", status: .idle),
        .init(key: "title:Data model", title: "Data model", status: .idle),
    ])
}

@Test func sideSessionRowKeepsItsStatusAndIsMarked() {
    let nodes = sidebarRow(["Fix the feed", "Started by Claude from Rework plan", "Running", "webapp"])
    #expect(ClaudeUIParser.parse(nodes).threads == [
        .init(key: "title:Fix the feed", title: "Fix the feed", status: .running, isSideSession: true),
    ])
}

@Test func aFolderNameIsNotMistakenForAStatus() {
    #expect(ClaudeUIParser.parse(sidebarRow(["Tidy up", "input-forms"])).threads.first?.status == .idle)
}

@Test func cloudSideSessionsGetNoEvents() {
    let tracker = ClaudeUITracker()
    let row = ClaudeUIState.Thread(key: "title:Fix the feed", title: "Fix the feed", status: .running, isSideSession: true)
    var s = open("Fix the feed", [row])
    var seen: [String] = []
    for i in 0..<10 {
        s.openStopVisible = i > 2   // it's the open thread, and gets to work
        seen += signals(tracker.update(s, focusedSession: "session_SIDE", now: t(Double(i))))
    }
    #expect(seen.isEmpty)
}

// A row without an id is tracked by title until its thread is opened. The two are one thread, not two.

@Test func aTitleRowWhoseIdIsLearnedMovesToThatId() {
    let tracker = ClaudeUITracker()
    let rows = [titled("Usage spike", .running)]
    _ = tracker.update(state(rows), focusedSession: nil, now: t(0))
    #expect(signals(tracker.update(state(rows), focusedSession: nil, now: t(3))) == ["title:Usage spike:working"])
    _ = tracker.update(open("Usage spike", rows), focusedSession: "session_U", now: t(4))
    let out = tracker.update(open("Usage spike", rows), focusedSession: "session_U", now: t(5))
    #expect(tracker.takeRetired() == ["title:Usage spike"])
    #expect(signals(out) == ["session_U:working"])
    #expect(out.first?.event.at == t(0))
}

// MARK: The open cloud thread without a sidebar row (sidebar hidden, or its layout changed again)

/// A tracker that knows the open thread "Rework plan" as session_R, and has just seen it idle at t(1).
private func trackerOnOpenThread() -> ClaudeUITracker {
    let tracker = ClaudeUITracker()
    _ = tracker.update(open("Rework plan", []), focusedSession: "session_R", now: t(0))
    _ = tracker.update(open("Rework plan", []), focusedSession: "session_R", now: t(1))
    return tracker
}
private func rework(stop: Bool, step: Bool = false, _ threads: [ClaudeUIState.Thread] = []) -> ClaudeUIState {
    var s = open("Rework plan", threads)
    s.openStopVisible = stop
    s.openStepRunning = step
    return s
}

@Test func withoutARowTheStopButtonGoingEndsTheTurn() {
    let tracker = trackerOnOpenThread()
    var queue = ConversationQueue()
    let id = ConversationID(agent: .claude, id: "session_R")
    func see(_ s: ClaudeUIState, _ at: Double) {
        for item in tracker.update(s, focusedSession: "session_R", now: t(at)) { queue.apply(item.event) }
    }
    see(rework(stop: true), 10)
    see(rework(stop: true), 20)
    #expect(queue.conversations[id]?.state == .working)
    see(rework(stop: false), 21)
    see(rework(stop: false), 23)
    #expect(queue.conversations[id]?.state == .working)   // could be a blip
    see(rework(stop: false), 24)
    #expect(queue.conversations[id]?.state == .done)
    #expect(queue.conversations[id]?.since == t(21))
    // The next turn counts too.
    see(rework(stop: true), 40)
    see(rework(stop: true), 43)
    #expect(queue.conversations[id]?.state == .working)
    #expect(queue.conversations[id]?.since == t(40))
}

@Test func aStopButtonBlipDoesNotEndTheTurn() {
    let tracker = trackerOnOpenThread()
    var seen: [String] = []
    for (at, stop) in [(10, true), (14, true), (15, false), (16, true), (17, false), (19, false)] {
        seen += signals(tracker.update(rework(stop: stop), focusedSession: "session_R", now: t(Double(at))))
    }
    #expect(!seen.contains("session_R:done"))
}

@Test func aRunningStepAfterTheStopButtonGoesKeepsTheTurnOpen() {
    let tracker = trackerOnOpenThread()
    _ = tracker.update(rework(stop: true), focusedSession: "session_R", now: t(10))
    #expect(!signals(tracker.update(rework(stop: false, step: true), focusedSession: "session_R", now: t(20))).contains("session_R:done"))
    #expect(!signals(tracker.update(rework(stop: false, step: true), focusedSession: "session_R", now: t(30))).contains("session_R:done"))
}

@Test func lookingAtAnotherThreadDoesNotEndTheTurn() {
    let tracker = trackerOnOpenThread()
    _ = tracker.update(rework(stop: true), focusedSession: "session_R", now: t(10))
    _ = tracker.update(rework(stop: false), focusedSession: "session_R", now: t(11))
    var seen: [String] = []
    seen += signals(tracker.update(open("Other", []), focusedSession: "session_O", now: t(12)))
    seen += signals(tracker.update(open("Other", []), focusedSession: "session_O", now: t(20)))
    seen += signals(tracker.update(rework(stop: false), focusedSession: "session_R", now: t(21)))   // just back: wait again
    #expect(!seen.contains("session_R:done"))
    #expect(signals(tracker.update(rework(stop: false), focusedSession: "session_R", now: t(24))) == ["session_R:done"])
}

@Test func theSidebarRowDecidesWhileItSaysRunning() {
    let tracker = trackerOnOpenThread()
    let running = [thread("session_R", .running)]
    var seen: [String] = []
    for (at, stop) in [(10, true), (13, true), (20, false), (30, false)] {
        seen += signals(tracker.update(rework(stop: stop, running), focusedSession: "session_R", now: t(Double(at))))
    }
    #expect(seen.filter { $0 == "session_R:working" }.count == 1)
    #expect(!seen.contains("session_R:done"))
}

@Test func aTurnTheRowEndsIsNotEndedTwice() {
    let tracker = trackerOnOpenThread()
    let row = { (s: ClaudeUIState.Status) in [thread("session_R", s)] }
    _ = tracker.update(rework(stop: true, row(.running)), focusedSession: "session_R", now: t(10))
    _ = tracker.update(rework(stop: true, row(.running)), focusedSession: "session_R", now: t(13))
    var seen = signals(tracker.update(rework(stop: true, row(.idle)), focusedSession: "session_R", now: t(20)))   // button lags
    for at in 21...30 { seen += signals(tracker.update(rework(stop: false, row(.idle)), focusedSession: "session_R", now: t(Double(at)))) }
    #expect(seen == ["session_R:done"])
}

@Test func hidingTheSidebarMidTurnKeepsItOneTurn() {
    let tracker = trackerOnOpenThread()
    let running = [thread("session_R", .running)]
    var seen: [String] = []
    seen += signals(tracker.update(rework(stop: true, running), focusedSession: "session_R", now: t(10)))
    seen += signals(tracker.update(rework(stop: true, running), focusedSession: "session_R", now: t(13)))
    seen += signals(tracker.update(rework(stop: true), focusedSession: "session_R", now: t(20)))            // hidden
    seen += signals(tracker.update(rework(stop: false), focusedSession: "session_R", now: t(30)))
    seen += signals(tracker.update(rework(stop: false), focusedSession: "session_R", now: t(33)))
    seen += signals(tracker.update(rework(stop: false, [thread("session_R", .idle)]), focusedSession: "session_R", now: t(40)))
    #expect(seen.filter { $0.hasSuffix(":working") || $0.hasSuffix(":done") } == ["session_R:working", "session_R:done"])
}

@Test func aTurnTooShortForTheRowToConfirmStillEnds() {
    let tracker = trackerOnOpenThread()
    var seen: [String] = []
    seen += signals(tracker.update(rework(stop: true, [thread("session_R", .running)]), focusedSession: "session_R", now: t(10)))
    for at in 12...16 { seen += signals(tracker.update(rework(stop: false, [thread("session_R", .idle)]), focusedSession: "session_R", now: t(Double(at)))) }
    #expect(seen == ["session_R:toolUse", "session_R:done"])
}
