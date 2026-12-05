import Foundation
import Testing
@testable import ContextWindowCore

private let a = ConversationID(agent: .claude, id: "local_a")
private let b = ConversationID(agent: .codex, id: "t-b")
private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 5_000_000 + s) }
private func turn(_ q: inout ConversationQueue, _ id: ConversationID, at s: Double) {
    q.apply(AgentEvent(conversation: id, signal: .working, at: t(s)))
    q.apply(AgentEvent(conversation: id, signal: .toolUse, at: t(s)))
}
private func update(_ p: inout PopupPolicy, _ q: ConversationQueue, at s: Double, playing: Bool = false) -> Bool {
    p.update(now: t(s), queue: q, isPlaying: playing, paused: false)
}

@Test func dismissedTurnDoesNotPopBack() {
    var q = ConversationQueue(), p = PopupPolicy(popupDelay: 4)
    turn(&q, a, at: 0)
    #expect(update(&p, q, at: 5))
    p.dismiss(queue: q)
    #expect(!p.isVisible)
    #expect(!update(&p, q, at: 6))
    #expect(!update(&p, q, at: 300))
}

@Test func nextTurnAfterDismissCanPop() {
    var q = ConversationQueue(), p = PopupPolicy(popupDelay: 4)
    turn(&q, a, at: 0)
    _ = update(&p, q, at: 5)
    p.dismiss(queue: q)
    q.apply(AgentEvent(conversation: a, signal: .done, at: t(20)))
    turn(&q, a, at: 30)
    #expect(!update(&p, q, at: 33))
    #expect(update(&p, q, at: 34))
}

@Test func dismissCoversEveryTurnWorkingAtThatMoment() {
    var q = ConversationQueue(), p = PopupPolicy(popupDelay: 4)
    turn(&q, a, at: 0)
    turn(&q, b, at: 1)
    _ = update(&p, q, at: 5)
    p.dismiss(queue: q)
    #expect(!update(&p, q, at: 10))
    turn(&q, b, at: 12)  // b starts a new turn: that one may pop
    #expect(update(&p, q, at: 16))
}

@Test func manualShowWorksAfterDismiss() {
    var q = ConversationQueue(), p = PopupPolicy(popupDelay: 4)
    turn(&q, a, at: 0)
    _ = update(&p, q, at: 5)
    p.dismiss(queue: q)
    p.showManually(now: t(6))
    #expect(update(&p, q, at: 7))
}

@Test func typingWhileShownMeansDismiss() {
    #expect(SpaceArming.typedWhileShown(secondsSinceLastKey: 0.1, secondsSinceShown: 3, playing: false))
    #expect(!SpaceArming.typedWhileShown(secondsSinceLastKey: 4, secondsSinceShown: 3, playing: false))
    #expect(!SpaceArming.typedWhileShown(secondsSinceLastKey: 0.1, secondsSinceShown: 3, playing: true))
    #expect(!SpaceArming.typedWhileShown(secondsSinceLastKey: 0.1, secondsSinceShown: 0.2, playing: false))  // the keystroke that was already happening as it appeared
}
