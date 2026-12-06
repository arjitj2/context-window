import Testing
@testable import ContextWindowCore

@Test func welcomeShowsOnlyOnAFreshInstall() {
    #expect(Welcome.shouldShow(welcomeShown: false, connectDeclined: false, connected: false))
    // Once seen, never again.
    #expect(!Welcome.shouldShow(welcomeShown: true, connectDeclined: false, connected: false))
    // An install that was already set up (connected, or Connect declined before the Welcome existed) skips it.
    #expect(!Welcome.shouldShow(welcomeShown: false, connectDeclined: false, connected: true))
    #expect(!Welcome.shouldShow(welcomeShown: false, connectDeclined: true, connected: false))
}

@Test func welcomeRowsForAClaudeUserNotYetConnected() {
    let rows = Welcome.rows(SetupFacts(claudeFound: true, connected: false, codexFound: false, cloudOn: false))
    #expect(rows.map(\.kind) == [.claude, .codex, .cloud])
    #expect(rows[0].status == .todo && rows[0].action == "Connect…")
    #expect(rows[0].detail.contains("~/.claude/settings.json"))
    #expect(rows[1].status == .done && rows[1].action == nil)
    #expect(rows[2].status == .optional && rows[2].action == "Turn On…")
}

@Test func welcomeTellsACodexOnlyUserToSkipClaude() {
    let rows = Welcome.rows(SetupFacts(claudeFound: false, connected: false, codexFound: true, cloudOn: false))
    #expect(rows[0].detail.contains("only use Codex"))
    #expect(rows[0].action == "Connect…")  // still possible, just not needed
    #expect(rows[1].detail.contains("skip Claude Code"))
}

@Test func welcomeRowsOnceEverythingIsOn() {
    let rows = Welcome.rows(SetupFacts(claudeFound: true, connected: true, codexFound: true, cloudOn: true))
    #expect(rows.allSatisfy { $0.status == .done && $0.action == nil })
    #expect(rows[2].title == "Cloud threads")
}
