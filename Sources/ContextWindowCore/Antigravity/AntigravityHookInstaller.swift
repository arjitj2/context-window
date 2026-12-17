import Foundation

/// Adds and removes Context Window's entry in Antigravity's global hooks file (~/.gemini/config/hooks.json).
/// The file maps hook names to their events, so Context Window owns exactly one named entry and never touches
/// the others. Pure: Data in, Data out. The app shows the before/after, makes the backup and writes the file.
///
/// No `PreToolUse` hook: in Antigravity a `PreToolUse` result without a decision means "allow", and Context
/// Window must never change whether a tool call needs your approval.
public enum AntigravityHookInstaller {
    public static let name = "context-window"
    /// Events whose handlers are listed flat, and those grouped under a tool `matcher`.
    static let flatEvents = ["PreInvocation", "Stop"]
    static let toolEvents = ["PostToolUse"]
    public static var events: [String] { flatEvents + toolEvents }
    /// Our handlers are the commands that contain this.
    public static let marker = ClaudeHookInstaller.marker

    public static func command(hookBinary: URL) -> String {
        "\"\(hookBinary.path)\" antigravity"
    }

    public static func install(into hooksFile: Data?, hookBinary: URL) throws -> Data {
        var root = try parse(hooksFile)
        let handler: [String: Any] = ["type": "command", "command": command(hookBinary: hookBinary), "timeout": 5]
        var entry: [String: Any] = [:]
        for event in flatEvents { entry[event] = [handler] }
        for event in toolEvents { entry[event] = [["matcher": "*", "hooks": [handler]]] }
        root[name] = entry
        return try serialize(root)
    }

    public static func uninstall(from hooksFile: Data) throws -> Data {
        var root = try parse(hooksFile)
        root[name] = nil
        return try serialize(root)
    }

    /// The file as Context Window writes it (keys sorted, two-space indent), with nothing changed.
    public static func normalized(_ hooksFile: Data?) throws -> Data {
        try serialize(parse(hooksFile))
    }

    public static func isInstalled(_ hooksFile: Data?) -> Bool {
        guard let root = try? parse(hooksFile), let entry = root[name] as? [String: Any] else { return false }
        if entry["enabled"] as? Bool == false { return false }
        return events.allSatisfy { commands(in: entry[$0]).contains { $0.contains(marker) } }
    }

    /// Commands in one event's list, flat handlers and matcher groups alike.
    private static func commands(in value: Any?) -> [String] {
        ((value as? [[String: Any]]) ?? []).flatMap { item -> [String] in
            if let inner = item["hooks"] as? [[String: Any]] { return inner.compactMap { $0["command"] as? String } }
            return [item["command"] as? String].compactMap { $0 }
        }
    }

    private static func parse(_ data: Data?) throws -> [String: Any] {
        guard let data, !data.allSatisfy({ $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }) else { return [:] }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ClaudeHookInstaller.Failure.malformedSettings
        }
        return object
    }

    private static func serialize(_ root: [String: Any]) throws -> Data {
        var data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys])
        data.append(0x0A)
        return data
    }
}
