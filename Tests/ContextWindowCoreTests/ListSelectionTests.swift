import Foundation
import Testing
@testable import ContextWindowCore

private func id(_ s: String) -> ConversationID { ConversationID(agent: .claude, id: s) }
private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 13_000_000 + s) }
/// Order with pinned "w": w (working), then done a, b, c, d (oldest first).
private func queue() -> ConversationQueue {
    var q = ConversationQueue()
    q.apply(AgentEvent(conversation: id("w"), signal: .working, at: t(50)))
    for (i, name) in ["a", "b", "c", "d"].enumerated() {
        q.apply(AgentEvent(conversation: id(name), signal: .done, at: t(Double(i))))
    }
    return q
}

@Test func selectionFollowsEntersDefaultUntilMoved() {
    let s = ListSelection()
    #expect(s.selected(in: queue(), pinned: id("w")) == id("a"))   // oldest done
}

@Test func arrowsMoveAndClampAtTheEnds() {
    var s = ListSelection()
    let q = queue()
    s.move(by: 1, in: q, pinned: id("w"))
    #expect(s.selected(in: q, pinned: id("w")) == id("b"))
    s.move(by: -5, in: q, pinned: id("w"))
    #expect(s.selected(in: q, pinned: id("w")) == id("w"))          // top: the pinned thread
    s.move(by: 99, in: q, pinned: id("w"))
    #expect(s.selected(in: q, pinned: id("w")) == id("d"))
}

@Test func vanishedChoiceFallsBackToTheDefault() {
    var s = ListSelection()
    var q = queue()
    s.move(by: 2, in: q, pinned: id("w"))                            // c
    q.markOpened(id("c"))
    #expect(s.selected(in: q, pinned: id("w")) == id("a"))
}

@Test func resetReturnsToTheDefault() {
    var s = ListSelection()
    s.move(by: 2, in: queue(), pinned: id("w"))
    s.reset()
    #expect(s.selected(in: queue(), pinned: id("w")) == id("a"))
}

@Test func windowScrollsToKeepTheSelectionVisible() {
    let rows = queue().stack(pinned: id("w"), limit: .max).rows      // w a b c d
    let top = ListSelection.window(rows, selected: id("a"), limit: 3)
    #expect(top.rows.map(\.id.id) == ["w", "a", "b"])
    #expect(top.hidden == 2)
    let bottom = ListSelection.window(rows, selected: id("d"), limit: 3)
    #expect(bottom.rows.map(\.id.id) == ["b", "c", "d"])
    #expect(bottom.hidden == 2)
}
