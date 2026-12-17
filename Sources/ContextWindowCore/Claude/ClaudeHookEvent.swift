import Foundation

/// One line of events.jsonl, as written by cw-hook from a Claude Code hook payload.
public struct ClaudeHookEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case promptSubmitted, needsInput, stopped, toolUse
    }

    public let cliSessionID: String
    public let kind: Kind
    public let transcriptPath: String?
    public let at: Date

    /// Notification types that mean the agent is blocked on the user.
    static let needsInputTypes: Set<String> = ["permission_prompt", "elicitation_dialog"]

    public static func parse(line: String) -> ClaudeHookEvent? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              (object["agent"] as? String ?? "claude") == "claude",
              let payload = object["payload"] as? [String: Any],
              let session = payload["session_id"] as? String,
              let name = payload["hook_event_name"] as? String,
              let kind = kind(for: name, payload: payload)
        else { return nil }
        let at = (object["receivedAt"] as? Double).map(Date.init(timeIntervalSince1970:)) ?? Date()
        return ClaudeHookEvent(cliSessionID: session, kind: kind,
                               transcriptPath: payload["transcript_path"] as? String, at: at)
    }

    private static func kind(for name: String, payload: [String: Any]) -> Kind? {
        switch name {
        case "UserPromptSubmit": return .promptSubmitted
        case "Stop": return .stopped
        case "PreToolUse", "PostToolUse": return .toolUse
        case "Notification":
            guard let type = payload["notification_type"] as? String, needsInputTypes.contains(type) else { return nil }
            return .needsInput
        default: return nil
        }
    }
}
