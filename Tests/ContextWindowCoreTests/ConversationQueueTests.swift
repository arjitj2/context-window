import Foundation
import Testing
@testable import ContextWindowCore

private let a = ConversationID(agent: .claude, id: "local_a")
private let b = ConversationID(agent: .codex, id: "thread-b")
private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 1_000_000 + s) }
private func ev(_ id: ConversationID, _ s: AgentSignal, _ at: Double) -> AgentEvent { AgentEvent(conversation: id, signal: s, at: t(at)) }

@Test func workingThenDoneThenNext() {
    var q = ConversationQueue()
    q.apply(ev(a, .working, 0))
    q.apply(ev(a, .done, 1))
    #expect(q.next()?.id == a)
    #expect(q.next()?.state == .done)
}

@Test func needsYouBeatsOlderDone() {
    var q = ConversationQueue()
    q.apply(ev(a, .done, 0))
    q.apply(ev(b, .needsYou, 5))
    #expect(q.next()?.id == b)
}

@Test func oldestDoneFirst() {
    var q = ConversationQueue()
    q.apply(ev(a, .done, 5))
    q.apply(ev(b, .done, 1))
    #expect(q.next()?.id == b)
}

@Test func activityResumesNeedsYouToWorking() {
    var q = ConversationQueue()
    q.apply(ev(a, .needsYou, 0))
    q.apply(ev(a, .activity, 2))
    #expect(q.conversations[a]?.state == .working)
}

@Test func activityOnUnknownOrDoneIsIgnored() {
    var q = ConversationQueue()
    q.apply(ev(a, .activity, 0))
    #expect(q.conversations.isEmpty)
    q.apply(ev(b, .done, 1))
    q.apply(ev(b, .activity, 2))
    #expect(q.conversations[b]?.state == .done)
}

@Test func doneWithoutPriorWorkingStillQueues() {
    var q = ConversationQueue()
    q.apply(ev(a, .done, 3))
    #expect(q.next()?.id == a)
}

@Test func duplicateDoneKeepsOriginalSince() {
    var q = ConversationQueue()
    q.apply(ev(a, .done, 1))
    q.apply(ev(a, .done, 9))
    #expect(q.conversations.count == 1)
    #expect(q.conversations[a]?.since == t(1))
}

@Test func markOpenedRemoves() {
    var q = ConversationQueue()
    q.apply(ev(a, .done, 1))
    q.markOpened(a)
    #expect(q.next() == nil)
    #expect(q.conversations.isEmpty)
}

@Test func dropStaleOnlyRemovesWorking() {
    var q = ConversationQueue()
    q.apply(ev(a, .working, 0))
    q.apply(ev(b, .done, 0))
    q.dropStale(now: t(1000), staleAfter: 600) { _ in nil }
    #expect(q.conversations[a] == nil)
    #expect(q.conversations[b] != nil)
}

@Test func dropStaleKeepsRecentActivity() {
    var q = ConversationQueue()
    q.apply(ev(a, .working, 0))
    q.dropStale(now: t(1000), staleAfter: 600) { _ in t(700) }   // transcript touched 300 s ago
    #expect(q.conversations[a] != nil)
    q.dropStale(now: t(1000), staleAfter: 600) { _ in nil }       // no file: falls back to since (0) → stale
    #expect(q.conversations[a] == nil)
}

@Test func dropStaleUsesLaterOfSinceAndActivity() {
    var q = ConversationQueue()
    q.apply(ev(a, .working, 900))
    q.dropStale(now: t(1000), staleAfter: 600) { _ in t(0) }      // old file, fresh turn → keep
    #expect(q.conversations[a] != nil)
}

@Test func anyWorkingAndEarliestSince() {
    var q = ConversationQueue()
    #expect(!q.anyWorking)
    #expect(q.earliestWorkingSince == nil)
    q.apply(ev(a, .working, 7))
    q.apply(ev(b, .working, 3))
    #expect(q.anyWorking)
    #expect(q.earliestWorkingSince == t(3))
}

@Test func infoSurvivesStateChanges() {
    var q = ConversationQueue()
    q.apply(ev(a, .working, 0))
    q.setInfo(ConversationInfo(title: "Fix login", folder: "/tmp/p"), for: a)
    q.apply(ev(a, .done, 1))
    #expect(q.conversations[a]?.info?.title == "Fix login")
}

@Test func orderedPutsNeedsYouThenDoneThenWorking() {
    var q = ConversationQueue()
    let c = ConversationID(agent: .claude, id: "local_c")
    q.apply(ev(c, .working, 0))
    q.apply(ev(a, .done, 1))
    q.apply(ev(b, .needsYou, 2))
    #expect(q.ordered().map(\.id) == [b, a, c])
}

@Test func removeForgetsAConversation() {
    var q = ConversationQueue()
    let id = ConversationID(agent: .claude, id: "title:X")
    q.apply(AgentEvent(conversation: id, signal: .working, at: Date(timeIntervalSince1970: 1)))
    q.remove(id)
    #expect(q.conversations[id] == nil)
}
