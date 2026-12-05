import Foundation
import Testing
@testable import ContextWindowCore

private func id(_ s: String) -> ConversationID { ConversationID(agent: .claude, id: s) }
private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 14_000_000 + s) }
private func q(_ events: [(String, AgentSignal, Double)]) -> ConversationQueue {
    var queue = ConversationQueue()
    for (name, s, at) in events { queue.apply(AgentEvent(conversation: id(name), signal: s, at: t(at))) }
    return queue
}

// Which mode: game inside the agent apps, glance everywhere else.

@Test func modeFollowsTheAppInFront() {
    #expect(PanelMode.for(frontmostBundleID: "com.anthropic.claudefordesktop") == .game)
    #expect(PanelMode.for(frontmostBundleID: "com.openai.codex") == .game)
    #expect(PanelMode.for(frontmostBundleID: "com.google.Chrome") == .glance)
    #expect(PanelMode.for(frontmostBundleID: nil) == .glance)
}

// The "Waiting on you" clock: from the oldest ready thread.

@Test func waitingClockStartsAtTheOldestReadyThread() {
    #expect(q([("a", .working, 0)]).waitingSince == nil)
    #expect(q([("a", .done, 10), ("b", .needsYou, 4), ("c", .working, 1)]).waitingSince == t(4))
}

@Test func answeringAnyAgentRestartsTheWaitingClock() {
    // "old" finished long ago and was never opened; you then prompt another thread.
    #expect(q([("old", .working, 0), ("old", .done, 5), ("b", .working, 100)]).waitingSince == t(100))
    // Approving a thread that needed you counts too.
    #expect(q([("old", .done, 5), ("b", .working, 6), ("b", .needsYou, 50), ("b", .toolUse, 80)]).waitingSince == t(80))
    #expect(q([("old", .done, 5), ("b", .working, 6), ("b", .needsYou, 50), ("b", .activity, 90)]).waitingSince == t(90))
    // A thread finishing after your prompt keeps the clock where your prompt left it.
    #expect(q([("old", .done, 5), ("b", .working, 100), ("b", .done, 130)]).waitingSince == t(100))
    // Commands on a thread already working are the agent, not you.
    #expect(q([("old", .done, 5), ("b", .working, 1), ("b", .toolUse, 60)]).waitingSince == t(5))
}

// When glance mode shows.

private func tick(_ p: inout GlancePolicy, _ queue: ConversationQueue, at s: Double, inAgentApp: Bool = false, lastKey: Double = -100) -> Bool {
    p.update(now: t(s), queue: queue, inAgentApp: inAgentApp, secondsSinceLastKey: s - lastKey)
}

@Test func glanceShowsOutsideAgentsWhenSomethingIsGoingOn() {
    var p = GlancePolicy()
    #expect(!tick(&p, q([("a", .working, 0)]), at: 10, inAgentApp: true))
    #expect(!tick(&p, q([("a", .working, 0)]), at: 11))              // just arrived: settle for 4 s
    #expect(!tick(&p, q([("a", .working, 0)]), at: 14.5))
    #expect(tick(&p, q([("a", .working, 0)]), at: 15))
}

@Test func glanceStaysAwayWithNothingGoingOn() {
    var p = GlancePolicy()
    _ = tick(&p, ConversationQueue(), at: 0, inAgentApp: true)
    #expect(!tick(&p, ConversationQueue(), at: 5))
}

@Test func glanceWaitsForTypingToStop() {
    var p = GlancePolicy()
    let queue = q([("a", .done, 0)])
    _ = tick(&p, queue, at: 0, inAgentApp: true)
    #expect(!tick(&p, queue, at: 5, lastKey: 3))                    // typing in Slack
    #expect(tick(&p, queue, at: 9, lastKey: 3))                     // 6 s quiet, 4 s out
}

@Test func typingAwayDismissesUntilSomethingNewIsReady() {
    var p = GlancePolicy()
    var queue = q([("a", .done, 0), ("b", .working, 0)])
    _ = tick(&p, queue, at: 0, inAgentApp: true)
    _ = tick(&p, queue, at: 5)                                       // left the agents: settle
    #expect(tick(&p, queue, at: 9))
    p.dismiss(queue: queue)
    #expect(!tick(&p, queue, at: 30))
    queue.apply(AgentEvent(conversation: id("b"), signal: .done, at: t(40)))   // b just finished
    #expect(tick(&p, queue, at: 41))
}

@Test func returningToTheAgentsClearsADismissal() {
    var p = GlancePolicy()
    let queue = q([("a", .done, 0)])
    _ = tick(&p, queue, at: 0, inAgentApp: true)
    _ = tick(&p, queue, at: 5)
    #expect(tick(&p, queue, at: 9))
    p.dismiss(queue: queue)
    #expect(!tick(&p, queue, at: 10))
    _ = tick(&p, queue, at: 20, inAgentApp: true)
    _ = tick(&p, queue, at: 30)                                      // back out: settle
    #expect(tick(&p, queue, at: 34))
}

@Test func glanceHidesInsideTheAgentApps() {
    var p = GlancePolicy()
    let queue = q([("a", .done, 0)])
    _ = tick(&p, queue, at: 0, inAgentApp: true)
    _ = tick(&p, queue, at: 5)
    #expect(tick(&p, queue, at: 9))
    #expect(!tick(&p, queue, at: 10, inAgentApp: true))
}

@Test func hotkeyShowsGlanceRightAwayEvenAfterADismissal() {
    var p = GlancePolicy()
    let queue = q([("a", .done, 0)])
    _ = tick(&p, queue, at: 0, inAgentApp: true)
    _ = tick(&p, queue, at: 5)
    p.dismiss(queue: queue)
    p.showNow()
    #expect(tick(&p, queue, at: 6))
}
