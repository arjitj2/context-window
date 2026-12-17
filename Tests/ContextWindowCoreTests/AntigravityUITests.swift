import Foundation
import Testing
@testable import ContextWindowCore

// A sidebar shaped like Antigravity's: a row group holding the link, the title text and a status area that shows
// a time label, the unread dot, or nothing (busy).

private enum Status { case time(String), dot, none }

private let rowClass = "relative w-full select-none cursor-pointer flex agy-sidebar-row group rounded-[7px] pl-2.5"
private let openRowClass = rowClass + " items-center bg-background shadow-sm ring-1 ring-inset ring-border"
private let closedRowClass = rowClass + " items-center hover:bg-sidebar-muted"

private func row(_ id: String, _ title: String, _ status: Status, open: Bool = false, depth: Int = 3) -> [UINode] {
    var nodes = [
        UINode(depth: depth, role: "AXGroup", cls: open ? openRowClass : closedRowClass),
        UINode(depth: depth + 1, role: "AXLink", desc: title, cls: "agy-button agy-button-custom", url: "http://127.0.0.1:51155/c/\(id)"),
        UINode(depth: depth + 1, role: "AXGroup", cls: "relative flex gap-2 grow"),
        UINode(depth: depth + 2, role: "AXStaticText", value: title),
        UINode(depth: depth + 1, role: "AXGroup", cls: "relative flex items-center shrink-0"),
        UINode(depth: depth + 2, role: "AXGroup", cls: "agy-row-actions flex"),
        UINode(depth: depth + 3, role: "AXButton", desc: "Archive conversation"),
        UINode(depth: depth + 3, role: "AXPopUpButton", desc: "More options"),
    ]
    switch status {
    case .time(let label): nodes.append(UINode(depth: depth + 2, role: "AXStaticText", value: label))
    case .dot:
        nodes.append(UINode(depth: depth + 2, role: "AXGroup", subrole: "AXEmptyGroup", cls: "relative flex items-center justify-center"))
        nodes.append(UINode(depth: depth + 3, role: "AXGroup", subrole: "AXEmptyGroup", cls: "absolute h-3.5 w-3.5 bg-primary rounded-full opacity-10"))
    case .none: break
    }
    return nodes
}

private func window(_ rows: [[UINode]], waiting: Bool = false) -> [UINode] {
    var nodes = [
        UINode(depth: 0, role: "AXWindow", title: "Antigravity"),
        UINode(depth: 1, role: "AXWebArea"),
        UINode(depth: 2, role: "AXLink", desc: "New Conversation", url: "http://127.0.0.1:51155/"),
        UINode(depth: 2, role: "AXHeading", title: "Projects"),
    ]
    nodes += rows.flatMap { $0 }
    if waiting {
        nodes.append(UINode(depth: 2, role: "AXStaticText", value: "Waiting for user input"))
        nodes.append(UINode(depth: 2, role: "AXButton", desc: "Cancel questionnaire"))
    }
    return nodes
}

@Test func antigravitySidebarRowsAndStatuses() {
    let state = AntigravityUIParser.parse(window([
        row("a1", "Catch UP", .none, open: true),
        row("b2", "Opportunity Linking Brief Review", .dot),
        row("c3", "Environment Setup Guide", .time("8d")),
        row("d4", "now", .time("now")),  // a title that looks like a time label
    ]))
    #expect(state.rows == [
        .init(id: "a1", title: "Catch UP", status: .busy),
        .init(id: "b2", title: "Opportunity Linking Brief Review", status: .unread),
        .init(id: "c3", title: "Environment Setup Guide", status: .idle),
        .init(id: "d4", title: "now", status: .idle),
    ])
    #expect(state.openID == "a1")
    #expect(!state.openWaitingForInput)
}

@Test func antigravityOpenConversationWaitingForInput() {
    let state = AntigravityUIParser.parse(window([row("a1", "Catch UP", .none, open: true)], waiting: true))
    #expect(state.openWaitingForInput)
    let question = AntigravityUIParser.parse([UINode(depth: 0, role: "AXButton", desc: "Cancel questionnaire")])
    #expect(question.openWaitingForInput)
}

@Test func antigravityNoHighlightedRowAndNoSidebar() {
    #expect(AntigravityUIParser.parse(window([row("c3", "Guide", .time("8d"))])).openID == nil)
    let empty = AntigravityUIParser.parse(window([]))
    #expect(empty.rows.isEmpty && empty.openID == nil)
}

@Test func antigravityRowLinksAndIDs() {
    let nodes = window([row("a1", "Catch UP", .none), row("c3", "Guide", .time("8d")), row("a1", "Catch UP", .none)])
    let links = AntigravityUIParser.rowLinkIndices(nodes)
    #expect(links.count == 2)
    #expect(nodes[links["a1"]!].role == "AXLink" && nodes[links["a1"]!].desc == "Catch UP")
    #expect(AntigravityUIParser.parse(nodes).rows.count == 2)  // a conversation listed twice is one row
    #expect(AntigravityUIParser.conversationID("http://127.0.0.1:1/c/abc-123?x=1") == "abc-123")
    #expect(AntigravityUIParser.conversationID("http://127.0.0.1:1/customizations") == nil)
    #expect(AntigravityUIParser.conversationID(nil) == nil)
}

@Test func uiNodeProbeTextKeepsURLs() {
    let nodes = UINode.parseProbeText("header\nAXLink desc=\"Catch UP\" url=\"http://127.0.0.1:1/c/a1\"\n")
    #expect(nodes.first?.url == "http://127.0.0.1:1/c/a1")
}

// MARK: Tracker

private func state(_ rows: [(String, AntigravityUIState.RowStatus)], open: String? = nil, waiting: Bool = false) -> AntigravityUIState {
    var s = AntigravityUIState()
    s.rows = rows.map { .init(id: $0.0, title: "T \($0.0)", status: $0.1) }
    s.openID = open
    s.openWaitingForInput = waiting
    return s
}

private let t0 = Date(timeIntervalSince1970: 1000)

private func signals(_ out: [(event: AgentEvent, info: ConversationInfo)]) -> [String] {
    out.map { "\($0.event.conversation.id):\($0.event.signal)" }
}

@Test func antigravityBusyRowWorksAfterThreeSecondsThenFinishes() {
    let tracker = AntigravityUITracker()
    #expect(tracker.update(state([("r", .idle)]), hookedIDs: [], now: t0).isEmpty)
    #expect(tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 1).isEmpty)
    #expect(tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 2).isEmpty)
    let working = tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 4)
    #expect(signals(working) == ["r:working"])
    #expect(working.first?.event.at == t0 + 1)
    #expect(working.first?.info.title == "T r")
    #expect(tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 9).isEmpty)
    #expect(signals(tracker.update(state([("r", .unread)]), hookedIDs: [], now: t0 + 10)) == ["r:done"])
    #expect(tracker.update(state([("r", .unread)]), hookedIDs: [], now: t0 + 11).isEmpty)
}

@Test func antigravityBriefBusyIsIgnored() {
    let tracker = AntigravityUITracker()
    _ = tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0)
    #expect(tracker.update(state([("r", .idle)]), hookedIDs: [], now: t0 + 1).isEmpty)
    #expect(tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 2).isEmpty)  // clock restarts
    #expect(tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 4).isEmpty)
    #expect(signals(tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 5)) == ["r:working"])
}

@Test func antigravityOpenQuestionNeedsYouThenWorksAgain() {
    let tracker = AntigravityUITracker()
    _ = tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0)
    #expect(signals(tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 3)) == ["r:working"])
    // Asking you, but another conversation is open: it reads as busy.
    #expect(tracker.update(state([("r", .busy)], open: "x", waiting: true), hookedIDs: [], now: t0 + 4).isEmpty)
    #expect(signals(tracker.update(state([("r", .busy)], open: "r", waiting: true), hookedIDs: [], now: t0 + 5)) == ["r:needsYou"])
    #expect(tracker.update(state([("r", .busy)], open: "r", waiting: true), hookedIDs: [], now: t0 + 6).isEmpty)
    #expect(signals(tracker.update(state([("r", .busy)], open: "r"), hookedIDs: [], now: t0 + 7)) == ["r:activity"])
    #expect(signals(tracker.update(state([("r", .idle)], open: "r"), hookedIDs: [], now: t0 + 8)) == ["r:done"])
}

@Test func antigravityQuestionOnOpenConversationCountsAtOnce() {
    let tracker = AntigravityUITracker()
    #expect(signals(tracker.update(state([("r", .busy)], open: "r", waiting: true), hookedIDs: [], now: t0)) == ["r:needsYou"])
}

@Test func antigravityHookedConversationsAreLeftToHooks() {
    let tracker = AntigravityUITracker()
    _ = tracker.update(state([("local", .busy), ("remote", .busy)]), hookedIDs: ["local"], now: t0)
    #expect(signals(tracker.update(state([("local", .busy), ("remote", .busy)]), hookedIDs: ["local"], now: t0 + 3)) == ["remote:working"])
}

@Test func antigravityWorkingRowMissingFromTheSidebarIsKept() {
    let tracker = AntigravityUITracker()
    _ = tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0)
    _ = tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 3)
    #expect(tracker.update(state([]), hookedIDs: [], now: t0 + 4).isEmpty)
    #expect(signals(tracker.update(state([("r", .idle)]), hookedIDs: [], now: t0 + 60)) == ["r:done"])
}

@Test func antigravityUnconfirmedRowMissingFromTheSidebarIsForgotten() {
    let tracker = AntigravityUITracker()
    _ = tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0)
    #expect(tracker.update(state([]), hookedIDs: [], now: t0 + 1).isEmpty)
    #expect(tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 2).isEmpty)  // its clock restarts
    #expect(tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 4).isEmpty)
    #expect(signals(tracker.update(state([("r", .busy)]), hookedIDs: [], now: t0 + 5)) == ["r:working"])
}

@Test func antigravityOpenConversationFromThePageAddress() {
    var nodes = window([row("c3", "Guide", .time("8d"))])
    nodes.append(UINode(depth: 1, role: "AXWebArea", title: "Untitled Conversation - Antigravity",
                        url: "http://127.0.0.1:51155/c/a1?project=p9"))
    #expect(AntigravityUIParser.parse(nodes).openID == "a1")
    // the highlighted row wins
    var both = window([row("c3", "Guide", .time("8d"), open: true)])
    both.append(UINode(depth: 1, role: "AXWebArea", url: "http://127.0.0.1:51155/c/a1"))
    #expect(AntigravityUIParser.parse(both).openID == "c3")
}

@Test func antigravityFocusMatchesProjectTitles() {
    let titles = ["a1": "Catch UP", "b2": "Opportunity Linking Brief Review", "c3": "Fix - the build"]
    #expect(AntigravityFocus.conversation(windowTitle: "Catch UP - 72nd-Street-La...", titles: titles) == "a1")
    #expect(AntigravityFocus.conversation(windowTitle: "Opportunity Linking Brief...", titles: titles) == "b2")
    #expect(AntigravityFocus.conversation(windowTitle: "Fix - the build", titles: titles) == "c3")
    #expect(AntigravityFocus.conversation(windowTitle: "Fix - the build - mabel", titles: titles) == "c3")
}
