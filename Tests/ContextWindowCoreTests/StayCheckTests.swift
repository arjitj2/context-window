import Foundation
import Testing
@testable import ContextWindowCore

private let claudeA = ConversationID(agent: .claude, id: "local_a")
private let codexB = ConversationID(agent: .codex, id: "t-b")
private let claudeApp = "com.anthropic.claudefordesktop", codexApp = "com.openai.codex"

@Test func stayedWhenWaitingAppIsFrontAndSessionFocused() {
    #expect(StayCheck.stayed(working: [claudeA], frontmostBundleID: claudeApp, focusedClaudeSession: "local_a"))
}

@Test func leftWhenAnotherAppIsFront() {
    #expect(!StayCheck.stayed(working: [claudeA], frontmostBundleID: "com.google.Chrome", focusedClaudeSession: "local_a"))
    #expect(!StayCheck.stayed(working: [codexB], frontmostBundleID: claudeApp, focusedClaudeSession: nil))
}

@Test func leftWhenAnotherClaudeConversationIsFocused() {
    #expect(!StayCheck.stayed(working: [claudeA], frontmostBundleID: claudeApp, focusedClaudeSession: "local_other"))
}

@Test func unknownClaudeFocusFallsBackToAppLevel() {
    #expect(StayCheck.stayed(working: [claudeA], frontmostBundleID: claudeApp, focusedClaudeSession: nil))
}

@Test func codexUsesAppLevelOnly() {
    #expect(StayCheck.stayed(working: [codexB], frontmostBundleID: codexApp, focusedClaudeSession: "local_zzz"))
}

@Test func anyWorkingConversationCounts() {
    #expect(StayCheck.stayed(working: [claudeA, codexB], frontmostBundleID: codexApp, focusedClaudeSession: "local_zzz"))
    #expect(!StayCheck.stayed(working: [], frontmostBundleID: codexApp, focusedClaudeSession: nil))
}

@Test func indexReportsMostRecentlyFocusedSession() {
    let dir = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appendingPathComponent("claude-code-sessions")
    let index = ClaudeSessionIndex(directory: dir)
    index.refresh()
    #expect(index.mostRecentlyFocusedLocalID() == "local_bbb")
}
