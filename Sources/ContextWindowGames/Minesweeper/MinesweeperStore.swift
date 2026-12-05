import Foundation

/// One level's record: boards played (cleared or lost; abandoned ones don't
/// count), boards cleared and the fastest clear.
public struct MinesweeperStats: Codable, Equatable, Sendable {
    public var played: Int
    public var won: Int
    public var best: TimeInterval?

    public init(played: Int = 0, won: Int = 0, best: TimeInterval? = nil) {
        self.played = played
        self.won = won
        self.best = best
    }
}

/// Keeps Minesweeper in a readable JSON file
/// (~/Library/Application Support/ContextWindow/minesweeper.json): the board in
/// progress, the ready-made next board for each level, and stats per level.
/// Every change is saved at once, atomically. On load, a ready board that isn't
/// a valid no-guess board for its level is discarded.
///
/// A file that exists but can't be read or decoded is moved aside to
/// `minesweeper.json.bad` (replacing any older one) and Minesweeper starts fresh.
public final class MinesweeperStore {
    private struct Stored: Codable {
        var session = MinesweeperSession()
        /// Keyed by `MinesweeperLevel.rawValue`, so the JSON reads `"easy": {…}`.
        var ready: [String: MinesweeperPuzzle] = [:]
        var stats: [String: MinesweeperStats] = [:]
    }

    private let file: URL
    private var stored: Stored

    public init(file: URL) {
        self.file = file
        guard FileManager.default.fileExists(atPath: file.path) else {
            stored = Stored()
            return
        }
        if let data = try? Data(contentsOf: file), var decoded = try? JSONDecoder().decode(Stored.self, from: data) {
            let stale = decoded.ready.filter { $0.key != $0.value.level.rawValue || !$0.value.isValid }.keys
            for key in stale { decoded.ready.removeValue(forKey: key) }
            stored = decoded
            if !stale.isEmpty { save() }
        } else {
            stored = Stored()
            Self.setAside(file)
        }
    }

    public var session: MinesweeperSession {
        get { stored.session }
        set {
            stored.session = newValue
            save()
        }
    }

    public func ready(_ level: MinesweeperLevel) -> MinesweeperPuzzle? {
        stored.ready[level.rawValue]
    }

    public func setReady(_ puzzle: MinesweeperPuzzle) {
        stored.ready[puzzle.level.rawValue] = puzzle
        save()
    }

    /// Hands out the ready board for `level` and forgets it.
    public func takeReady(_ level: MinesweeperLevel) -> MinesweeperPuzzle? {
        guard let puzzle = stored.ready.removeValue(forKey: level.rawValue) else { return nil }
        save()
        return puzzle
    }

    public func stats(_ level: MinesweeperLevel) -> MinesweeperStats {
        stored.stats[level.rawValue] ?? MinesweeperStats()
    }

    public var totalWon: Int {
        MinesweeperLevel.allCases.reduce(0) { $0 + stats($1).won }
    }

    public func recordWin(_ win: MinesweeperWin) {
        var s = stats(win.level)
        s.played += 1
        s.won += 1
        s.best = min(s.best ?? win.time, win.time)
        stored.stats[win.level.rawValue] = s
        save()
    }

    public func recordLoss(_ level: MinesweeperLevel) {
        var s = stats(level)
        s.played += 1
        stored.stats[level.rawValue] = s
        save()
    }

    /// Writes the file (pretty, sorted keys) via a temp file renamed over the old one.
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
