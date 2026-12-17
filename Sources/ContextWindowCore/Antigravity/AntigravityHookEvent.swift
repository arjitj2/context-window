import Foundation

/// One line of events.jsonl, as written by cw-hook from an Antigravity hook payload (~/.gemini/config/hooks.json).
/// Antigravity's hook contract is documented inside Antigravity; its payload keys are camelCase protojson, which
/// leaves out fields at their zero value (a 0 `invocationNum`, a false `fullyIdle`).
public struct AntigravityHookEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// The first model call of a turn: you sent a prompt (or a turn otherwise began).
        case turnStarted
        /// A later model call in the same turn.
        case modelCall
        /// A tool step finished.
        case toolUse
        /// The execution loop stopped. `backgroundRunning`: Antigravity said background tasks are still going.
        case stopped(backgroundRunning: Bool)
    }

    public let conversationID: String
    public let kind: Kind
    public let transcriptPath: String?
    public let cwd: String?
    public let at: Date

    public static func parse(line: String) -> AntigravityHookEvent? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              object["agent"] as? String == Agent.antigravity.rawValue,
              let payload = object["payload"] as? [String: Any],
              let conversation = payload["conversationId"] as? String, !conversation.isEmpty,
              let name = payload["hookEventName"] as? String,
              let kind = kind(for: name, payload: payload)
        else { return nil }
        let at = (object["receivedAt"] as? Double).map(Date.init(timeIntervalSince1970:)) ?? Date()
        return AntigravityHookEvent(conversationID: conversation, kind: kind,
                                    transcriptPath: payload["transcriptPath"] as? String, cwd: payload["cwd"] as? String, at: at)
    }

    /// Whether the event comes from the Antigravity desktop app (its data lives in ~/.gemini/antigravity), not
    /// its CLI (`antigravity-cli`) or IDE (`antigravity-ide`), which share the same global hooks.
    public var isDesktopApp: Bool {
        transcriptPath?.contains("/.gemini/antigravity/") == true
    }

    private static func kind(for name: String, payload: [String: Any]) -> Kind? {
        switch name {
        case "PreInvocation":
            let number = (payload["invocationNum"] as? NSNumber)?.intValue ?? 0
            return number == 0 ? .turnStarted : .modelCall
        case "PostToolUse": return .toolUse
        case "Stop":
            // Only an explicit false counts: a missing field must not keep a finished turn working forever.
            return .stopped(backgroundRunning: payload["fullyIdle"] as? Bool == false)
        default: return nil
        }
    }
}
