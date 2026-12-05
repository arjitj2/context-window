import Foundation

public struct CodexSessionMeta: Equatable, Sendable {
    public let id: String
    public let originator: String
    public let cwd: String?
    /// A subagent spawned by another thread: it runs inside the parent's turn and has no title or sidebar row.
    public let isSubagent: Bool
    public init(id: String, originator: String, cwd: String?, isSubagent: Bool = false) {
        self.id = id
        self.originator = originator
        self.cwd = cwd
        self.isSubagent = isSubagent
    }
}

/// Parses lines of Codex rollout logs (~/.codex/sessions/YYYY/MM/DD/*.jsonl). Undocumented format.
public enum CodexLogParser {
    /// Event types that mean Codex is blocked on the user. Names come from the Codex binary;
    /// whether Codex Desktop writes them to rollout files is not yet verified.
    static let needsYouTypes: Set<String> = [
        "exec_approval_request", "apply_patch_approval_request", "request_user_input",
        "request_permissions", "elicitation_request",
    ]

    public static func meta(fromLine line: String) -> CodexSessionMeta? {
        guard let object = json(line), object["type"] as? String == "session_meta",
              let payload = object["payload"] as? [String: Any],
              let id = payload["id"] as? String
        else { return nil }
        let isSubagent = (payload["source"] as? [String: Any])?["subagent"] != nil
        return CodexSessionMeta(id: id, originator: payload["originator"] as? String ?? "",
                                cwd: payload["cwd"] as? String, isSubagent: isSubagent)
    }

    public static func signal(fromLine line: String) -> (AgentSignal, Date)? {
        guard let object = json(line) else { return nil }
        if object["type"] as? String == "response_item",
           let payload = object["payload"] as? [String: Any], let type = payload["type"] as? String {
            let at = (object["timestamp"] as? String).flatMap(parseDate) ?? Date()
            switch type {
            case "function_call", "custom_tool_call": return (.toolUse, at)
            case "reasoning", "agent_message": return (.output, at)
            case "message" where payload["role"] as? String == "assistant": return (.output, at)
            default: return nil
            }
        }
        guard object["type"] as? String == "event_msg",
              let payload = object["payload"] as? [String: Any],
              let type = payload["type"] as? String
        else { return nil }
        let at = (object["timestamp"] as? String).flatMap(parseDate) ?? Date()
        switch type {
        case "task_started": return (.working, at)
        case "task_complete", "turn_aborted": return (.done, at)
        case _ where needsYouTypes.contains(type): return (.needsYou, at)
        default: return (.activity, at)
        }
    }

    public static func isDesktop(_ meta: CodexSessionMeta) -> Bool {
        meta.originator.lowercased().contains("desktop")
    }

    private static func json(_ line: String) -> [String: Any]? {
        try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
    }

    private static func parseDate(_ string: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: string) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: string)
    }
}
