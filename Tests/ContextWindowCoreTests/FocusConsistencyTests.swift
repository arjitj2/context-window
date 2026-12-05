import Foundation
import Testing
@testable import ContextWindowCore

// A new Claude thread has no session yet: Claude logs focus "null". The popup rule and the switched-away rule
// must agree on that, or the game slides in and out every tick.

private let busyA = ConversationID(agent: .claude, id: "local_a")
private func busy() -> ConversationQueue {
    var q = ConversationQueue()
    q.apply(AgentEvent(conversation: busyA, signal: .working, at: Date()))
    return q
}

@Test func noThreadOpenIsNotStayingAndIsSwitchedAway() {
    let claude = "com.anthropic.claudefordesktop"
    #expect(!StayCheck.isStaying(busyA, frontmostBundleID: claude, focusedClaudeSession: StayCheck.noThread, focusedCodexThread: nil))
    #expect(StayCheck.switchedAway(in: busy(), frontmostBundleID: claude, focusedClaudeSession: StayCheck.noThread))
}

@Test func unknownFocusNeitherHidesNorBlocks() {
    let claude = "com.anthropic.claudefordesktop"
    #expect(StayCheck.isStaying(busyA, frontmostBundleID: claude, focusedClaudeSession: nil, focusedCodexThread: nil))
    #expect(!StayCheck.switchedAway(in: busy(), frontmostBundleID: claude, focusedClaudeSession: nil))
}

@Test func stayingAndSwitchedAwayNeverBothHold() {
    let fronts: [String?] = ["com.anthropic.claudefordesktop", "com.openai.codex", "com.google.Chrome", nil]
    let claudeFocus: [String?] = [nil, StayCheck.noThread, "local_a", "session_other"]
    let codexFocus: [String?] = [nil, StayCheck.noThread, "t-a", "title:Other"]
    var q = busy()
    q.apply(AgentEvent(conversation: ConversationID(agent: .codex, id: "t-a"), signal: .working, at: Date()))
    for front in fronts {
        for cf in claudeFocus {
            for xf in codexFocus {
                let away = StayCheck.switchedAway(in: q, frontmostBundleID: front, focusedClaudeSession: cf, focusedCodexThread: xf)
                let anyOfferable = q.conversations.keys.contains {
                    StayCheck.isStaying($0, frontmostBundleID: front, focusedClaudeSession: cf, focusedCodexThread: xf)
                }
                #expect(!(away && anyOfferable), "front=\(front ?? "nil") claude=\(cf ?? "nil") codex=\(xf ?? "nil")")
            }
        }
    }
}

@Test func trackerIgnoresTheNoThreadMarker() {
    let tracker = ClaudeUITracker()
    var s = ClaudeUIState()
    s.openStopVisible = true
    _ = tracker.update(s, focusedSession: StayCheck.noThread, now: Date())
    s.openStreaming = true
    #expect(tracker.update(s, focusedSession: StayCheck.noThread, now: Date()).isEmpty)
}
