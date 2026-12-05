import Foundation

/// Keeps the installed cw-hook (Application Support/ContextWindow/bin) the same as the one inside the
/// app, so an app that was replaced by an update doesn't keep running the old hook.
public enum HookRefresh {
    /// True when the installed copy is missing or its bytes differ from the bundled one.
    /// Nothing to compare against (no bundled binary) is never stale.
    public static func isStale(installed: Data?, bundled: Data?) -> Bool {
        guard let bundled else { return false }
        return installed != bundled
    }

    /// Copies `bundled` to `installed` (creating its folder, mode 755), replacing what's there.
    public static func install(from bundled: URL, to installed: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: installed.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.removeItem(at: installed)
        try fm.copyItem(at: bundled, to: installed)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: installed.path)
    }

    /// When connected and the installed copy is stale, re-copies it. Returns whether it copied.
    @discardableResult
    public static func refreshIfStale(connected: Bool, bundled: URL, installed: URL) throws -> Bool {
        guard connected else { return false }
        guard isStale(installed: try? Data(contentsOf: installed), bundled: try? Data(contentsOf: bundled)) else { return false }
        try install(from: bundled, to: installed)
        return true
    }
}
