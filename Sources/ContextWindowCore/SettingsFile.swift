import Foundation

/// Careful reads and writes of the agents' hook files (~/.claude/settings.json, ~/.gemini/config/hooks.json).
public enum SettingsFile {
    /// nil when the file doesn't exist. Throws when it exists but can't be read, so it's never
    /// mistaken for "missing" and overwritten.
    public static func read(_ url: URL) throws -> Data? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try Data(contentsOf: url)
    }

    /// Writes through symlinks (e.g. a dotfiles repo) instead of replacing the link with a plain file.
    public static func write(_ data: Data, to url: URL) throws {
        let target = url.resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: target, options: .atomic)
    }
}
