import Testing
@testable import ContextWindowCore

@Test func isAgentAppKnowsClaudeAndCodex() {
    #expect(StayCheck.isAgentApp("com.anthropic.claudefordesktop") && StayCheck.isAgentApp("com.openai.codex"))
    #expect(!StayCheck.isAgentApp("com.google.Chrome") && !StayCheck.isAgentApp(nil))
}
