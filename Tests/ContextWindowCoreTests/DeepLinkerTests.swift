import Foundation
import Testing
@testable import ContextWindowCore

@Test func deepLinkURLs() {
    #expect(DeepLinker.url(for: ConversationID(agent: .claude, id: "local_abc"))?.absoluteString == "claude://code/continue?session=local_abc")
    #expect(DeepLinker.url(for: ConversationID(agent: .codex, id: "0199-x"))?.absoluteString == "codex://threads/0199-x")
    #expect(DeepLinker.bundleID(for: .claude) == "com.anthropic.claudefordesktop")
    #expect(DeepLinker.bundleID(for: .codex) == "com.openai.codex")
}
