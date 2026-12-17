import Foundation

/// URLs that open a specific conversation in its desktop app (undocumented app routes).
public enum DeepLinker {
    /// nil when there's no addressable id (a sidebar thread known only by title).
    public static func url(for id: ConversationID) -> URL? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_")
        let safe = id.id.addingPercentEncoding(withAllowedCharacters: allowed) ?? id.id
        switch id.agent {
        case .claude:
            if id.id.hasPrefix("local_") { return URL(string: "claude://code/continue?session=\(safe)") }
            if id.id.hasPrefix("session_") || id.id.hasPrefix("cse_") { return URL(string: "claude://code/\(safe)") }
            return nil
        case .codex:
            return id.id.hasPrefix("title:") ? nil : URL(string: "codex://threads/\(safe)")
        case .antigravity:
            return nil  // Antigravity's links only start a new prompt; ↩ presses its sidebar row instead
        }
    }

    public static func bundleID(for agent: Agent) -> String {
        switch agent {
        case .claude: "com.anthropic.claudefordesktop"
        case .codex: "com.openai.codex"
        case .antigravity: "com.google.antigravity"
        }
    }
}
