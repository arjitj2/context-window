import Foundation

/// Every filesystem location the app touches, rooted at an injectable home directory.
public struct Paths: Sendable {
    public let home: URL

    public init(home: URL) {
        self.home = home
    }

    public static let live = Paths(home: FileManager.default.homeDirectoryForCurrentUser)

    private var appSupport: URL { home.appendingPathComponent("Library/Application Support") }

    public var supportDir: URL { appSupport.appendingPathComponent("ContextWindow") }
    public var eventsFile: URL { supportDir.appendingPathComponent("events.jsonl") }
    public var hookBinary: URL { supportDir.appendingPathComponent("bin/cw-hook") }
    public var configFile: URL { supportDir.appendingPathComponent("config.json") }
    public var debugLog: URL { supportDir.appendingPathComponent("debug.log") }
    public var gamesFile: URL { supportDir.appendingPathComponent("games.json") }
    public var sudokuFile: URL { supportDir.appendingPathComponent("sudoku.json") }
    public var minesweeperFile: URL { supportDir.appendingPathComponent("minesweeper.json") }
    public var chessFile: URL { supportDir.appendingPathComponent("chess.json") }
    public var mergeFile: URL { supportDir.appendingPathComponent("merge.json") }
    public var claudeDir: URL { home.appendingPathComponent(".claude") }
    public var claudeAppSupport: URL { appSupport.appendingPathComponent("Claude") }
    public var codexDir: URL { home.appendingPathComponent(".codex") }
    public var claudeSettings: URL { home.appendingPathComponent(".claude/settings.json") }
    public var claudeSessionsDir: URL { appSupport.appendingPathComponent("Claude/claude-code-sessions") }
    public var codexSessionsDir: URL { home.appendingPathComponent(".codex/sessions") }
    public var codexSessionIndex: URL { home.appendingPathComponent(".codex/session_index.jsonl") }
    public var claudeMainLog: URL { home.appendingPathComponent("Library/Logs/Claude/main.log") }
    /// Antigravity (the desktop app) keeps its data in ~/.gemini/antigravity; its CLI and IDE use sibling folders.
    public var antigravityDir: URL { home.appendingPathComponent(".gemini/antigravity") }
    public var antigravitySummaries: URL { antigravityDir.appendingPathComponent("conversation_summaries.db") }
    public var antigravityConversationsDir: URL { antigravityDir.appendingPathComponent("conversations") }
    /// Antigravity's global lifecycle hooks, shared by the desktop app, its CLI and its IDE.
    public var antigravityHooks: URL { home.appendingPathComponent(".gemini/config/hooks.json") }
}
