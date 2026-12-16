import Foundation

/// The one line cw-hook appends to events.jsonl. Only the fields Context Window reads are kept, so
/// tool inputs/outputs and prompts never get copied to disk.
public enum HookRecord {
    static let keptFields = ["hook_event_name", "session_id", "transcript_path", "notification_type"]
    /// Antigravity's hook payloads use camelCase keys. Its `lastUserInput` (the prompt) is never kept.
    static let antigravityFields = ["hookEventName", "conversationId", "transcriptPath", "cwd", "terminationReason",
                                    "invocationNum", "fullyIdle"]

    public static func line(agent: String, payload: [String: Any], now: Date) -> Data? {
        var kept: [String: Any] = [:]
        if agent == Agent.antigravity.rawValue {
            for key in antigravityFields {
                switch payload[key] {
                case let value as String: kept[key] = value
                case let value as NSNumber: kept[key] = value  // numbers and booleans
                default: break
                }
            }
        } else {
            for key in keptFields { if let value = payload[key] as? String { kept[key] = value } }
        }
        let record: [String: Any] = ["agent": agent, "receivedAt": now.timeIntervalSince1970, "payload": kept]
        guard var data = try? JSONSerialization.data(withJSONObject: record, options: [.withoutEscapingSlashes]) else { return nil }
        data.append(0x0A)
        return data
    }

    /// What cw-hook prints on stdout. Antigravity reads every hook's stdout as a JSON result and logs an error
    /// for anything else; an empty object asks for nothing. Claude Code needs no output.
    public static func reply(agent: String) -> Data? {
        agent == Agent.antigravity.rawValue ? Data("{}\n".utf8) : nil
    }
}
