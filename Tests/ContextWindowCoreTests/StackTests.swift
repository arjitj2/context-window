import Foundation
import Testing
@testable import ContextWindowCore

private func id(_ s: String) -> ConversationID { ConversationID(agent: .claude, id: s) }
private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 12_000_000 + s) }
private func q(_ events: [(String, AgentSignal, Double)]) -> ConversationQueue {
    var queue = ConversationQueue()
    for (name, s, at) in events { queue.apply(AgentEvent(conversation: id(name), signal: s, at: t(at))) }
    return queue
}

// Row order: the thread you're waiting on, then needs you, done (oldest first), other working (newest first).

@Test func pinnedThreadComesFirstThenReadyThenWorking() {
    let queue = q([("refactor", .working, 10), ("game", .done, 5), ("login", .done, 2), ("approve", .needsYou, 8), ("other", .working, 12)])
    let stack = queue.stack(pinned: id("refactor"), limit: 10)
    #expect(stack.rows.map(\.id.id) == ["refactor", "approve", "login", "game", "other"])
    #expect(stack.hidden == 0)
}

@Test func stackCapsRowsAndCountsTheRest() {
    let queue = q([("a", .done, 1), ("b", .done, 2), ("c", .done, 3), ("d", .done, 4), ("e", .working, 5)])
    let stack = queue.stack(pinned: nil, limit: 3)
    #expect(stack.rows.map(\.id.id) == ["a", "b", "c"])
    #expect(stack.hidden == 2)
}

@Test func missingPinnedThreadIsIgnored() {
    let queue = q([("a", .done, 1)])
    #expect(queue.stack(pinned: id("gone"), limit: 3).rows.map(\.id.id) == ["a"])
}

// Enter: needs you, then the thread you were waiting on if it's done, then oldest done, then the waiting thread.

@Test func enterPrefersTheWaitedOnThreadOnceDone() {
    let queue = q([("game", .done, 1), ("refactor", .working, 2), ("refactor", .done, 9)])
    #expect(queue.returnTarget(preferring: id("refactor"))?.id.id == "refactor")
}

@Test func enterStillPutsNeedsYouFirst() {
    let queue = q([("refactor", .done, 2), ("approve", .needsYou, 5)])
    #expect(queue.returnTarget(preferring: id("refactor"))?.id.id == "approve")
}

@Test func enterGoesToOldestDoneWhileTheWaitedOnThreadWorks() {
    let queue = q([("game", .done, 1), ("refactor", .working, 2)])
    #expect(queue.returnTarget(preferring: id("refactor"))?.id.id == "game")
}

@Test func enterFallsBackToTheWaitedOnThreadWhenNothingIsReady() {
    let queue = q([("refactor", .working, 2), ("other", .working, 9)])
    #expect(queue.returnTarget(preferring: id("refactor"))?.id.id == "refactor")
}
