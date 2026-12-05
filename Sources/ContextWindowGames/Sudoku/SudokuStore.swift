import Foundation

/// One level's record: how many puzzles were solved and the fastest time.
public struct SudokuStats: Codable, Equatable, Sendable {
    public var solved: Int
    public var best: TimeInterval?

    public init(solved: Int = 0, best: TimeInterval? = nil) {
        self.solved = solved
        self.best = best
    }
}

/// Keeps Sudoku in a readable JSON file
/// (~/Library/Application Support/ContextWindow/sudoku.json): the session in
/// progress (with its undo history), the ready-made next puzzle for each level,
/// and stats per level. Every change is saved at once, atomically. On load, a
/// ready puzzle that doesn't grade as its stored level is discarded.
///
/// A file that exists but can't be read or decoded is moved aside to
/// `sudoku.json.bad` (replacing any older one) and Sudoku starts fresh, so a
/// bad file never crashes the app and is never silently overwritten.
public final class SudokuStore {
    private struct Stored: Codable {
        var session = SudokuSession()
        /// Keyed by `SudokuLevel.rawValue`, so the JSON reads `"easy": {…}`.
        var ready: [String: SudokuPuzzle] = [:]
        var stats: [String: SudokuStats] = [:]
    }

    private let file: URL
    private var stored: Stored

    public init(file: URL) {
        self.file = file
        let fm = FileManager.default
        guard fm.fileExists(atPath: file.path) else {
            stored = Stored()
            return
        }
        if let data = try? Data(contentsOf: file), var decoded = try? JSONDecoder().decode(Stored.self, from: data) {
            // A ready puzzle that no longer grades as its level (the ladder
            // changed since it was made) is dropped, so a fresh one gets made.
            // The puzzle in progress is left alone.
            let stale = decoded.ready.filter { SudokuGrader.level(of: $0.value.clues) != $0.value.level }.keys
            for key in stale { decoded.ready.removeValue(forKey: key) }
            stored = decoded
            if !stale.isEmpty { save() }
        } else {
            stored = Stored()
            Self.setAside(file)
        }
    }

    public var session: SudokuSession {
        get { stored.session }
        set {
            stored.session = newValue
            save()
        }
    }

    public func ready(_ level: SudokuLevel) -> SudokuPuzzle? {
        stored.ready[level.rawValue]
    }

    public func setReady(_ puzzle: SudokuPuzzle) {
        stored.ready[puzzle.level.rawValue] = puzzle
        save()
    }

    /// Hands out the ready puzzle for `level` and forgets it.
    public func takeReady(_ level: SudokuLevel) -> SudokuPuzzle? {
        guard let puzzle = stored.ready.removeValue(forKey: level.rawValue) else { return nil }
        save()
        return puzzle
    }

    public func stats(_ level: SudokuLevel) -> SudokuStats {
        stored.stats[level.rawValue] ?? SudokuStats()
    }

    public var totalSolved: Int {
        SudokuLevel.allCases.reduce(0) { $0 + stats($1).solved }
    }

    public func recordSolve(_ summary: SolveSummary) {
        var s = stats(summary.level)
        s.solved += 1
        s.best = min(s.best ?? summary.time, summary.time)
        stored.stats[summary.level.rawValue] = s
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
