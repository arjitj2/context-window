import Foundation

/// Keeps Merge in a readable JSON file (~/Library/Application Support/ContextWindow/merge.json): the game in
/// progress, the board before its last slide (for undo), the best score, games finished and the highest tile
/// ever made. Every change is saved at once, atomically.
///
/// A file that exists but can't be read or decoded is moved aside to `merge.json.bad` (replacing any older one)
/// and Merge starts fresh.
public final class MergeStore {
    struct Stored: Codable, Equatable {
        var board: MergeBoard?
        var previous: MergeBoard?
        var best = 0
        var finished = 0
        var highestTile = 0
    }

    private let file: URL
    private(set) var stored: Stored

    public init(file: URL) {
        self.file = file
        guard FileManager.default.fileExists(atPath: file.path) else {
            stored = Stored()
            return
        }
        if let data = try? Data(contentsOf: file), let decoded = try? JSONDecoder().decode(Stored.self, from: data),
           decoded.board.map(Self.isValid) ?? true, decoded.previous.map(Self.isValid) ?? true {
            stored = decoded
        } else {
            stored = Stored()
            Self.setAside(file)
        }
    }

    public var board: MergeBoard? { stored.board }
    public var previous: MergeBoard? { stored.previous }
    public var best: Int { stored.best }
    public var finished: Int { stored.finished }
    public var highestTile: Int { stored.highestTile }

    /// Saves the game in progress and what undo goes back to, keeping the best score and highest tile up to date.
    public func update(board: MergeBoard, previous: MergeBoard?) {
        stored.board = board
        stored.previous = previous
        stored.best = max(stored.best, board.score)
        stored.highestTile = max(stored.highestTile, board.highest)
        save()
    }

    /// A game ran out of moves.
    public func recordFinished() {
        stored.finished += 1
        save()
    }

    /// Writes the file (pretty, sorted keys) via a temp file renamed over the old one.
    public func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? Self.encoder.encode(stored) { try? data.write(to: file, options: .atomic) }
    }

    /// 16 cells, each empty or a power of two from 2 up.
    private static func isValid(_ board: MergeBoard) -> Bool {
        board.cells.count == MergeBoard.cellCount && board.score >= 0
            && board.cells.allSatisfy { $0 == 0 || ($0 >= 2 && $0 & ($0 - 1) == 0) }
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
