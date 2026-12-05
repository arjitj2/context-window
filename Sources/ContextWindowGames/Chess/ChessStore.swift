import Foundation

/// One level's record: puzzles started, puzzles solved first try (no wrong
/// move, no hint), and the current and best runs of first-try solves.
public struct ChessStats: Codable, Equatable, Sendable {
    public var played: Int
    public var solvedFirstTry: Int
    public var streak: Int
    public var bestStreak: Int

    public init(played: Int = 0, solvedFirstTry: Int = 0, streak: Int = 0, bestStreak: Int = 0) {
        self.played = played
        self.solvedFirstTry = solvedFirstTry
        self.streak = streak
        self.bestStreak = bestStreak
    }
}

/// Keeps chess in a readable JSON file
/// (~/Library/Application Support/ContextWindow/chess.json): the puzzle in
/// progress (the puzzle, the moves made, the missed and hinted flags, the cursor), the ids
/// played per level, and stats per level. Every change is saved at once,
/// atomically.
///
/// A file that exists but can't be read or decoded (including a puzzle in
/// progress whose moves don't replay) is moved aside to `chess.json.bad`
/// (replacing any older one) and chess starts fresh.
public final class ChessStore {
    private struct Stored: Codable {
        var session = ChessSession()
        /// Keyed by `ChessLevel.rawValue`, so the JSON reads `"easy": {…}`.
        var stats: [String: ChessStats] = [:]
        var played: [String: [String]] = [:]
    }

    public let file: URL
    private var stored: Stored

    public init(file: URL) {
        self.file = file
        guard FileManager.default.fileExists(atPath: file.path) else {
            stored = Stored()
            return
        }
        if let data = try? Data(contentsOf: file), let decoded = try? JSONDecoder().decode(Stored.self, from: data) {
            stored = decoded
        } else {
            stored = Stored()
            Self.setAside(file)
        }
    }

    public var session: ChessSession {
        get { stored.session }
        set {
            stored.session = newValue
            save()
        }
    }

    public func stats(_ level: ChessLevel) -> ChessStats {
        stored.stats[level.rawValue] ?? ChessStats()
    }

    public var totalPlayed: Int {
        ChessLevel.allCases.reduce(0) { $0 + stats($1).played }
    }

    /// Ids of the puzzles started at `level` since its pool last ran out.
    public func playedIDs(_ level: ChessLevel) -> Set<String> {
        Set(stored.played[level.rawValue] ?? [])
    }

    /// A puzzle starts: it counts as played and isn't drawn again until the pool runs out.
    public func recordStart(_ puzzle: ChessPuzzle) {
        stored.stats[puzzle.level.rawValue, default: ChessStats()].played += 1
        if !playedIDs(puzzle.level).contains(puzzle.id) {
            stored.played[puzzle.level.rawValue, default: []].append(puzzle.id)
        }
        save()
    }

    /// Every puzzle at `level` has been played: start over.
    public func resetPlayed(_ level: ChessLevel) {
        stored.played[level.rawValue] = nil
        save()
    }

    public func recordSolve(_ summary: ChessSolveSummary) {
        var s = stats(summary.level)
        if summary.firstTry {
            s.solvedFirstTry += 1
            s.streak += 1
            s.bestStreak = max(s.bestStreak, s.streak)
        } else {
            s.streak = 0
        }
        stored.stats[summary.level.rawValue] = s
        save()
    }

    /// An unsolved puzzle was given up: the streak ends.
    public func recordAbandon(_ level: ChessLevel) {
        stored.stats[level.rawValue, default: ChessStats()].streak = 0
        save()
    }

    /// Writes the file (pretty, sorted keys) via a temp file renamed over the
    /// old one, creating the directory if needed.
    public func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? Self.encoder.encode(stored) { try? data.write(to: file, options: .atomic) }
    }

    private static func setAside(_ file: URL) {
        let fm = FileManager.default
        let bad = file.deletingLastPathComponent().appendingPathComponent(file.lastPathComponent + ".bad")
        try? fm.removeItem(at: bad)
        try? fm.moveItem(at: file, to: bad)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
}
