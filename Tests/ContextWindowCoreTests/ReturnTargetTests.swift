import Foundation
import Testing
@testable import ContextWindowCore

private let a = ConversationID(agent: .claude, id: "local_a")
private let b = ConversationID(agent: .codex, id: "t-b")
private let c = ConversationID(agent: .claude, id: "local_c")
private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 6_000_000 + s) }
private func q(_ events: [(ConversationID, AgentSignal, Double)]) -> ConversationQueue {
    var queue = ConversationQueue()
    for (id, s, at) in events { queue.apply(AgentEvent(conversation: id, signal: s, at: t(at))) }
    return queue
}

@Test func enterPrefersReadyConversations() {
    #expect(q([(a, .working, 0), (b, .done, 5)]).returnTarget()?.id == b)
    #expect(q([(a, .done, 0), (b, .needsYou, 5)]).returnTarget()?.id == b)
}

@Test func enterGoesToMostRecentWorkingWhenNothingReady() {
    #expect(q([(a, .working, 0), (c, .working, 9), (b, .working, 4)]).returnTarget()?.id == c)
}

@Test func enterHasNoTargetWhenQueueEmpty() {
    #expect(ConversationQueue().returnTarget() == nil)
}
