import Foundation

/// The one line cw-hook appends to events.jsonl. Only the fields Context Window reads are kept, so
/// tool inputs/outputs and prompts never get copied to disk.
public enum HookRecord {
    static let keptFields = ["hook_event_name", "session_id", "transcript_path", "notification_type"]

    public static func line(agent: String, payload: [String: Any], now: Date) -> Data? {
        var kept: [String: Any] = [:]
        for key in keptFields { if let value = payload[key] as? String { kept[key] = value } }
        let record: [String: Any] = ["agent": agent, "receivedAt": now.timeIntervalSince1970, "payload": kept]
        guard var data = try? JSONSerialization.data(withJSONObject: record, options: [.withoutEscapingSlashes]) else { return nil }
        data.append(0x0A)
        return data
    }
}
