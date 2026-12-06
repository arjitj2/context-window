import Foundation

/// Adds and removes Context Window's entries in ~/.claude/settings.json. Pure: Data in, Data out.
/// The app shows the before/after, makes the backup and writes the file.
public enum ClaudeHookInstaller {
    public static let events = ["UserPromptSubmit", "Notification", "Stop", "PreToolUse", "PostToolUse"]
    /// Our entries are the hook commands that contain this.
    public static let marker = "cw-hook"

    public enum Failure: Error, Equatable {
        case malformedSettings
    }

    public static func command(hookBinary: URL) -> String {
        "\"\(hookBinary.path)\" claude"
    }

    public static func install(into settings: Data?, hookBinary: URL) throws -> Data {
        var root = try parse(settings)
        var hooks = try hooksObject(root)
        let entry: [String: Any] = [
            "matcher": "",
            "hooks": [["type": "command", "command": command(hookBinary: hookBinary), "timeout": 5]],
        ]
        for event in events {
            var list = try groups(hooks, event)
            list.removeAll(where: isOurs)
            list.append(entry)
            hooks[event] = list
        }
        root["hooks"] = hooks
        return try serialize(root)
    }

    public static func uninstall(from settings: Data) throws -> Data {
        var root = try parse(settings)
        var hooks = try hooksObject(root)
        for (event, _) in hooks {
            guard var list = hooks[event] as? [[String: Any]] else { continue }
            list.removeAll(where: isOurs)
            hooks[event] = list.isEmpty ? nil : list
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks
        return try serialize(root)
    }

    /// The settings as Context Window writes them (keys sorted, two-space indent), with nothing changed, so a
    /// preview can show what Connect adds apart from how the file is laid out.
    public static func normalized(_ settings: Data?) throws -> Data {
        try serialize(parse(settings))
    }

    public static func isInstalled(_ settings: Data?) -> Bool {
        guard let root = try? parse(settings), let hooks = try? hooksObject(root) else { return false }
        return events.allSatisfy { event in ((try? groups(hooks, event)) ?? []).contains(where: isOurs) }
    }

    // MARK: - Helpers

    private static func parse(_ data: Data?) throws -> [String: Any] {
        guard let data, !data.allSatisfy({ $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }) else { return [:] }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure.malformedSettings
        }
        return object
    }

    private static func hooksObject(_ root: [String: Any]) throws -> [String: Any] {
        guard let value = root["hooks"] else { return [:] }
        guard let hooks = value as? [String: Any] else { throw Failure.malformedSettings }
        return hooks
    }

    private static func groups(_ hooks: [String: Any], _ event: String) throws -> [[String: Any]] {
        guard let value = hooks[event] else { return [] }
        guard let list = value as? [[String: Any]] else { throw Failure.malformedSettings }
        return list
    }

    /// A matcher group is ours when every hook in it is a cw-hook command.
    private static func isOurs(_ group: [String: Any]) -> Bool {
        guard let inner = group["hooks"] as? [[String: Any]], !inner.isEmpty else { return false }
        return inner.allSatisfy { ($0["command"] as? String)?.contains(marker) == true }
    }

    private static func serialize(_ root: [String: Any]) throws -> Data {
        var data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys])
        data.append(0x0A)
        return data
    }
}
