import Foundation

/// An agent whose hooks Context Window can connect to: which file they live in, what Connect says, and the
/// pure edits to that file. The app shows the change, backs the file up and writes it.
public enum HookSetup: String, CaseIterable, Sendable {
    case claudeCode, antigravity

    public var name: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .antigravity: "Antigravity"
        }
    }

    public func file(in paths: Paths) -> URL {
        switch self {
        case .claudeCode: paths.claudeSettings
        case .antigravity: paths.antigravityHooks
        }
    }

    /// The file as it's shown to you.
    public var displayPath: String {
        switch self {
        case .claudeCode: "~/.claude/settings.json"
        case .antigravity: "~/.gemini/config/hooks.json"
        }
    }

    /// The Connect window's explanation, above the change.
    public var intro: String {
        switch self {
        case .claudeCode:
            "Context Window adds five hooks to Claude Code's settings so it sees when a Claude conversation is working, "
                + "needs you or is done. Here is exactly what changes. Your current file is backed up first, and your other "
                + "hooks and settings stay as they are."
        case .antigravity:
            "Context Window adds one entry, \"\(AntigravityHookInstaller.name)\", to Antigravity's hooks so it sees when an "
                + "Antigravity conversation starts and finishes a turn. Its hooks only report; they never allow, block or change "
                + "what the agent does. Here is exactly what changes. Your current file is backed up first, and your other hooks stay as they are."
        }
    }

    public func install(into data: Data?, hookBinary: URL) throws -> Data {
        switch self {
        case .claudeCode: try ClaudeHookInstaller.install(into: data, hookBinary: hookBinary)
        case .antigravity: try AntigravityHookInstaller.install(into: data, hookBinary: hookBinary)
        }
    }

    public func uninstall(from data: Data) throws -> Data {
        switch self {
        case .claudeCode: try ClaudeHookInstaller.uninstall(from: data)
        case .antigravity: try AntigravityHookInstaller.uninstall(from: data)
        }
    }

    public func normalized(_ data: Data?) throws -> Data {
        switch self {
        case .claudeCode: try ClaudeHookInstaller.normalized(data)
        case .antigravity: try AntigravityHookInstaller.normalized(data)
        }
    }

    public func isInstalled(_ data: Data?) -> Bool {
        switch self {
        case .claudeCode: ClaudeHookInstaller.isInstalled(data)
        case .antigravity: AntigravityHookInstaller.isInstalled(data)
        }
    }

    /// Whether Context Window's hooks are in this agent's file on disk.
    public func isConnected(paths: Paths) -> Bool {
        isInstalled(try? Data(contentsOf: file(in: paths)))
    }
}
