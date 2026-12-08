import Foundation
import Testing
@testable import ContextWindowCore

private let a = ConversationID(agent: .claude, id: "local_a")
private let b = ConversationID(agent: .codex, id: "t-b")
private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 2_000_000 + s) }
private func queue(_ events: [(ConversationID, AgentSignal, Double)]) -> ConversationQueue {
    var q = ConversationQueue()
    for (id, s, at) in events { q.apply(AgentEvent(conversation: id, signal: s, at: t(at))) }
    return q
}

@Test func quickTurnNeverShows() {
    var p = PopupPolicy(popupDelay: 4)
    let working = queue([(a, .working, 0), (a, .toolUse, 0)])
    let done = queue([(a, .working, 0), (a, .toolUse, 0), (a, .done, 3)])
    for s in stride(from: 0.0, to: 3.0, by: 0.25) { #expect(!run(&p, now: t(s), queue: working, isPlaying: false, paused: false)) }
    for s in stride(from: 3.0, to: 60.0, by: 1) { #expect(!run(&p, now: t(s), queue: done, isPlaying: false, paused: false)) }
}

@Test func showsAfterDelay() {
    var p = PopupPolicy(popupDelay: 4)
    let q = queue([(a, .working, 0), (a, .toolUse, 0)])
    #expect(!run(&p, now: t(3.9), queue: q, isPlaying: false, paused: false))
    #expect(run(&p, now: t(4.0), queue: q, isPlaying: false, paused: false))
}

@Test func staysWhilePlayingAfterDone() {
    var p = PopupPolicy(popupDelay: 4)
    _ = p.update(now: t(5), queue: queue([(a, .working, 0), (a, .toolUse, 0)]), isPlaying: false, paused: false)
    let done = queue([(a, .working, 0), (a, .toolUse, 0), (a, .done, 10)])
    #expect(run(&p, now: t(10), queue: done, isPlaying: true, paused: false))
    #expect(run(&p, now: t(110), queue: done, isPlaying: true, paused: false))
}

@Test func leavesSoonAfterTheThreadFinishes() {
    var p = PopupPolicy(popupDelay: 4)
    _ = p.update(now: t(5), queue: queue([(a, .working, 0), (a, .toolUse, 0)]), isPlaying: false, paused: false)
    let done = queue([(a, .working, 0), (a, .toolUse, 0), (a, .done, 10)])
    #expect(run(&p, now: t(10), queue: done, isPlaying: false, paused: false))   // long enough to see the ✓
    #expect(run(&p, now: t(11.5), queue: done, isPlaying: false, paused: false))
    #expect(!run(&p, now: t(12.25), queue: done, isPlaying: false, paused: false))
}

@Test func aThreadWorkingElsewhereDoesNotKeepTheGameUp() {
    var p = PopupPolicy(popupDelay: 4)
    let busy = queue([(a, .working, 0), (a, .toolUse, 0), (b, .working, 1), (b, .toolUse, 1)])
    _ = p.update(now: t(5), queue: busy, isPlaying: false, paused: false, eligible: { $0 == a })
    let aDone = queue([(a, .working, 0), (a, .toolUse, 0), (b, .working, 1), (b, .toolUse, 1), (a, .done, 10)])
    let justDone = p.update(now: t(10), queue: aDone, isPlaying: false, paused: false, eligible: { $0 == a })
    let after = p.update(now: t(13), queue: aDone, isPlaying: false, paused: false, eligible: { $0 == a })
    #expect(justDone)
    #expect(!after)
}

@Test func staysWhileAnotherIsWorking() {
    var p = PopupPolicy(popupDelay: 4)
    let q = queue([(a, .working, 0), (a, .toolUse, 0), (b, .working, 1), (b, .toolUse, 1), (a, .done, 10)])
    _ = p.update(now: t(5), queue: q, isPlaying: false, paused: false)
    #expect(run(&p, now: t(300), queue: q, isPlaying: false, paused: false))
}

@Test func pausedSuppresses() {
    var p = PopupPolicy(popupDelay: 4)
    let q = queue([(a, .working, 0), (a, .toolUse, 0)])
    #expect(!run(&p, now: t(10), queue: q, isPlaying: false, paused: true))
    #expect(run(&p, now: t(11), queue: q, isPlaying: false, paused: false))
    #expect(!run(&p, now: t(12), queue: q, isPlaying: false, paused: true))
}

@Test func manualShowSurvivesIdleUntilHide() {
    var p = PopupPolicy(popupDelay: 4)
    let empty = ConversationQueue()
    p.showManually(now: t(0))
    #expect(run(&p, now: t(500), queue: empty, isPlaying: false, paused: true))
    p.hide()
    #expect(!run(&p, now: t(501), queue: empty, isPlaying: false, paused: false))
}

@Test func bannerPrefersNeedsYou() {
    var q = queue([(a, .done, 0), (b, .needsYou, 5)])
    q.setInfo(ConversationInfo(title: "Trip brief"), for: b)
    #expect(PopupPolicy.banner(for: q) == .needsYou(title: "Trip brief"))
    #expect(PopupPolicy.banner(for: queue([(a, .working, 0), (a, .toolUse, 0)])) == nil)
}

@Test func displayTitleFallsBackToFolderThenAgent() {
    var q = queue([(a, .done, 0)])
    #expect(q.conversations[a]?.displayTitle == "Claude")
    q.setInfo(ConversationInfo(title: "", folder: "/Users/me/repos/blog"), for: a)
    #expect(q.conversations[a]?.displayTitle == "blog")
    q.setInfo(ConversationInfo(title: "Fix login", folder: "/x"), for: a)
    #expect(q.conversations[a]?.displayTitle == "Fix login")
}

/// #expect can't call a mutating method directly.
private func run(_ p: inout PopupPolicy, now: Date, queue: ConversationQueue, isPlaying: Bool, paused: Bool) -> Bool {
    p.update(now: now, queue: queue, isPlaying: isPlaying, paused: paused)
}

private func run(_ p: inout PopupPolicy, now: Date, queue: ConversationQueue, stayed: Bool) -> Bool {
    p.update(now: now, queue: queue, isPlaying: false, paused: false, eligible: { _ in stayed })
}

@Test func doesNotAutoShowWhenUserLeft() {
    var p = PopupPolicy(popupDelay: 4)
    let q = queue([(a, .working, 0), (a, .toolUse, 0)])
    #expect(!run(&p, now: t(5), queue: q, stayed: false))
    #expect(!run(&p, now: t(60), queue: q, stayed: false))
}

@Test func showsWhenUserComesBackWhileStillWorking() {
    var p = PopupPolicy(popupDelay: 4)
    let q = queue([(a, .working, 0), (a, .toolUse, 0)])
    #expect(!run(&p, now: t(5), queue: q, stayed: false))
    #expect(!run(&p, now: t(30), queue: q, stayed: true))   // just arrived: settle first
    #expect(run(&p, now: t(31.5), queue: q, stayed: true))
}

@Test func leavingAfterShownKeepsItUp() {
    var p = PopupPolicy(popupDelay: 4)
    let q = queue([(a, .working, 0), (a, .toolUse, 0)])
    #expect(run(&p, now: t(5), queue: q, stayed: true))
    #expect(run(&p, now: t(6), queue: q, stayed: false))
}
