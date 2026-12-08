import Foundation
import Testing
@testable import ContextWindowCore

private let a = ConversationID(agent: .claude, id: "local_a")
private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 8_000_000 + s) }
private func q(_ events: [(AgentSignal, Double)]) -> ConversationQueue {
    var queue = ConversationQueue()
    for (s, at) in events { queue.apply(AgentEvent(conversation: a, signal: s, at: t(at))) }
    return queue
}
/// Runs the policy from 0 to `s` in 0.25 s ticks (like the app) and returns visibility at `s`.
private func shows(_ queue: ConversationQueue, at s: Double, staying: @escaping (Double) -> Bool = { _ in true },
                   lastKeyAt: Double = -100) -> Bool {
    var p = PopupPolicy(popupDelay: 4)
    var visible = false
    var now = 0.0
    while now <= s + 0.0001 {
        let tick = now
        visible = p.update(now: t(tick), queue: queue, isPlaying: false, paused: false,
                           secondsSinceLastKey: tick - lastKeyAt, eligible: { _ in staying(tick) })
        now += 0.25
    }
    return visible
}

// Any working turn earns the game 4 s in, whatever the agent is doing.

@Test func longThinkingShowsAtDelay() {
    #expect(!shows(q([(.working, 0)]), at: 3.75))
    #expect(shows(q([(.working, 0)]), at: 4))
}

@Test func textArrivingDoesNotHoldTheGame() {
    // The agent writing to you doesn't change when it appears: a rule you can't see isn't predictable.
    #expect(!shows(q([(.working, 0), (.output, 2)]), at: 3.75))
    #expect(shows(q([(.working, 0), (.output, 2)]), at: 4))
}

@Test func commandAfterTextEarnsTheGame() {
    let queue = q([(.working, 0), (.output, 2), (.toolUse, 9)])
    #expect(shows(queue, at: 9.25))
}

@Test func newTextAfterCommandKeepsItUp() {
    #expect(shows(q([(.working, 0), (.output, 2), (.toolUse, 9), (.output, 12)]), at: 20))
}

// Never pop while the user is typing.

@Test func typingHoldsThePopup() {
    let queue = q([(.working, 0)])
    #expect(!shows(queue, at: 5, lastKeyAt: 4.5))
    #expect(!shows(queue, at: 8.25, lastKeyAt: 4.5))  // 3.75 s quiet: not yet
    #expect(shows(queue, at: 8.5, lastKeyAt: 4.5))    // 4 s after the last keystroke (e.g. sending a queued message) → back
}

// Arriving at a busy thread offers the game after a short settle.

@Test func arrivingAtBusyThreadShowsAfterSettle() {
    let queue = q([(.working, 0), (.toolUse, 1)])
    let arrivesAt = 60.0
    #expect(!shows(queue, at: 59, staying: { $0 >= arrivesAt }))
    #expect(!shows(queue, at: 61, staying: { $0 >= arrivesAt }))
    #expect(shows(queue, at: 61.5, staying: { $0 >= arrivesAt }))
}

// Esc means "not this turn": leaving and coming back doesn't bring it back; the next prompt does.

@Test func dismissLastsTheTurnEvenAfterLeavingAndReturning() {
    var p = PopupPolicy(popupDelay: 4)
    let queue = q([(.working, 0), (.toolUse, 1)])
    var here = true
    func tick(_ s: Double) -> Bool {
        p.update(now: t(s), queue: queue, isPlaying: false, paused: false, secondsSinceLastKey: 100, eligible: { _ in here })
    }
    #expect(!tick(0))
    #expect(tick(5))
    p.dismiss(queue: queue)
    #expect(!tick(6))
    here = false
    #expect(!tick(10))   // left
    here = true
    #expect(!tick(11))
    #expect(!tick(30))   // still this turn
    var next = queue
    next.apply(AgentEvent(conversation: a, signal: .done, at: t(40)))
    next.apply(AgentEvent(conversation: a, signal: .working, at: t(50)))   // the next prompt
    let early = p.update(now: t(53), queue: next, isPlaying: false, paused: false, secondsSinceLastKey: 100, eligible: { _ in true })
    let offered = p.update(now: t(54.5), queue: next, isPlaying: false, paused: false, secondsSinceLastKey: 100, eligible: { _ in true })
    #expect(!early)
    #expect(offered)
}

// A command from a conversation the app didn't know was working (e.g. restarted mid-turn) counts as working.

@Test func toolUseOnUnknownConversationStartsWorking() {
    let queue = q([(.toolUse, 5)])
    #expect(queue.conversations[a]?.state == .working)
    #expect(queue.conversations[a]?.since == t(5))
}

// Reasons for the log.

@Test func holdReasonsForTypingAndWriting() {
    var p = PopupPolicy(popupDelay: 4)
    let writing = q([(.working, 0), (.output, 2)]).conversations[a]!
    let quiet = q([(.working, 0)]).conversations[a]!
    _ = p.update(now: t(0), queue: q([(.working, 0)]), isPlaying: false, paused: false, secondsSinceLastKey: 100)
    #expect(p.holdReason(for: writing, now: t(10), paused: false, staying: true, secondsSinceLastKey: 100) == nil)
    #expect(p.holdReason(for: quiet, now: t(10), paused: false, staying: true, secondsSinceLastKey: 0.3) == .userTyping)
    #expect(p.holdReason(for: quiet, now: t(10), paused: false, staying: true, secondsSinceLastKey: 100) == nil)
}

// Typing hides it for now; it comes back once the user has stopped typing for 3 s. Esc stays dismissed.

@Test func typingHideComesBackFourSecondsAfterSending() {
    var p = PopupPolicy(popupDelay: 4)
    let queue = q([(.working, 0), (.toolUse, 1)])
    func tick(_ s: Double, lastKey: Double) -> Bool {
        p.update(now: t(s), queue: queue, isPlaying: false, paused: false, secondsSinceLastKey: s - lastKey)
    }
    #expect(!tick(0, lastKey: -100))
    #expect(tick(5, lastKey: -100))
    p.hide()                                  // typing while shown
    #expect(!tick(6, lastKey: 5.9))
    #expect(!tick(9, lastKey: 5.9))            // 3.1 s quiet: not yet
    #expect(tick(10, lastKey: 5.9))            // 4.1 s after sending: waiting again → back
}

@Test func escapeStaysDismissedWhileHere() {
    var p = PopupPolicy(popupDelay: 4)
    let queue = q([(.working, 0), (.toolUse, 1)])
    _ = p.update(now: t(0), queue: queue, isPlaying: false, paused: false, secondsSinceLastKey: 100)
    _ = p.update(now: t(5), queue: queue, isPlaying: false, paused: false, secondsSinceLastKey: 100)
    p.dismiss(queue: queue)
    let later = p.update(now: t(30), queue: queue, isPlaying: false, paused: false, secondsSinceLastKey: 100)
    #expect(!later)
}
