import Foundation
import Testing
@testable import ContextWindowCore

private func focusLine(_ id: String?) -> String {
    "2026-11-30 17:28:38 [info] [CCD] LocalSessions.setFocusedSession: sessionId=\(id ?? "null")"
}

@Test func parsesFocusLines() {
    #expect(ClaudeFocusTracker.focus(fromLine: focusLine("local_abc")) == .some("local_abc"))
    #expect(ClaudeFocusTracker.focus(fromLine: focusLine("session_01YV")) == .some("session_01YV"))
    #expect(ClaudeFocusTracker.focus(fromLine: focusLine(nil)) == .some(nil))
    #expect(ClaudeFocusTracker.focus(fromLine: "2026-11-30 17:28:39 [info] handoff: publishing session_01YV") == nil)
}

@Test func trackerStartsFromTheLastFocusInTheLog() {
    let log = makeTempDir().appendingPathComponent("main.log")
    write([focusLine("local_old"), "noise", focusLine(nil), focusLine("local_a"), "more noise"].joined(separator: "\n") + "\n", to: log)
    let tracker = ClaudeFocusTracker(log: log)
    #expect(tracker.hasSignal)
    #expect(tracker.focusedSession() == "local_a")
}

@Test func trackerFollowsSwitchesIncludingCloudThreads() {
    let log = makeTempDir().appendingPathComponent("main.log")
    write(focusLine("local_a") + "\n", to: log)
    let tracker = ClaudeFocusTracker(log: log)
    append(focusLine(nil) + "\n" + focusLine("session_cloud") + "\n", to: log)
    #expect(tracker.focusedSession() == "session_cloud")
}

@Test func trackerTreatsNullAsNoCodeThread() {
    let log = makeTempDir().appendingPathComponent("main.log")
    write(focusLine("local_a") + "\n", to: log)
    let tracker = ClaudeFocusTracker(log: log)
    append(focusLine(nil) + "\n", to: log)
    #expect(tracker.hasSignal)
    #expect(tracker.focusedSession() == nil)
}

@Test func trackerWithoutAnyFocusLineHasNoSignal() {
    let log = makeTempDir().appendingPathComponent("main.log")
    write("just noise\n", to: log)
    #expect(!ClaudeFocusTracker(log: log).hasSignal)
}

@Test func trackerSurvivesLogRotation() {
    let log = makeTempDir().appendingPathComponent("main.log")
    write(String(repeating: "x", count: 5000) + "\n" + focusLine("local_a") + "\n", to: log)
    let tracker = ClaudeFocusTracker(log: log)
    write(focusLine("local_b") + "\n", to: log)  // rotated: a fresh, smaller main.log
    #expect(tracker.focusedSession() == "local_b")
}

// Switching to another thread in the agent's app hides the game; other apps don't.

private let a = ConversationID(agent: .claude, id: "local_a")
private let claude = "com.anthropic.claudefordesktop"
private func busy(_ ids: [ConversationID]) -> ConversationQueue {
    var q = ConversationQueue()
    for id in ids { q.apply(AgentEvent(conversation: id, signal: .working, at: Date())) }
    return q
}

@Test func switchingToAnotherClaudeThreadCountsAsSwitchedAway() {
    #expect(StayCheck.switchedAway(in: busy([a]), frontmostBundleID: claude, focusedClaudeSession: "session_cloud"))
    #expect(StayCheck.switchedAway(in: busy([a]), frontmostBundleID: claude, focusedClaudeSession: StayCheck.noThread))  // Claude: no thread open
}

@Test func stayingOnABusyThreadIsNotSwitchedAway() {
    #expect(!StayCheck.switchedAway(in: busy([a]), frontmostBundleID: claude, focusedClaudeSession: "local_a"))
}

@Test func otherAppsAreNotSwitchedAway() {
    #expect(!StayCheck.switchedAway(in: busy([a]), frontmostBundleID: "com.google.Chrome", focusedClaudeSession: "session_cloud"))
}

@Test func codexWithoutBusyThreadIsSwitchedAway() {
    let codex = "com.openai.codex"
    #expect(StayCheck.switchedAway(in: busy([a]), frontmostBundleID: codex, focusedClaudeSession: "local_a"))
    #expect(!StayCheck.switchedAway(in: busy([a, ConversationID(agent: .codex, id: "t")]), frontmostBundleID: codex, focusedClaudeSession: nil))
}
