import Foundation
import Testing
@testable import ContextWindowCore

private let a = ConversationID(agent: .claude, id: "local_a")
private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 7_000_000 + s) }
private func working(toolAt tool: Double?) -> ConversationQueue {
    var q = ConversationQueue()
    q.apply(AgentEvent(conversation: a, signal: .working, at: t(0)))
    if let tool { q.apply(AgentEvent(conversation: a, signal: .toolUse, at: t(tool))) }
    return q
}

@Test func reasonIsNilWhenItWouldShow() {
    let p = PopupPolicy(popupDelay: 4)
    #expect(p.holdReason(for: working(toolAt: 1).conversations[a]!, now: t(5), paused: false, staying: true) == nil)
}

@Test func reasonExplainsEachHold() {
    let p = PopupPolicy(popupDelay: 4)
    let c = working(toolAt: 1).conversations[a]!
    #expect(p.holdReason(for: c, now: t(2), paused: false, staying: true) == .tooSoon)
    #expect(p.holdReason(for: c, now: t(5), paused: true, staying: true) == .paused)
    #expect(p.holdReason(for: c, now: t(5), paused: false, staying: false) == .onOtherThread)
}

@Test func reasonReportsDismissedTurns() {
    var p = PopupPolicy(popupDelay: 4)
    let q = working(toolAt: 1)
    p.dismiss(queue: q)
    #expect(p.holdReason(for: q.conversations[a]!, now: t(5), paused: false, staying: true) == .dismissed)
}
