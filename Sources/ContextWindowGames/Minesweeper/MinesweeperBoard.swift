import Foundation

/// A board being played: the puzzle, which cells are open or flagged, the
/// cursor and the time so far. A board that hit a mine keeps that cell in `exploded`.
public struct MinesweeperBoard: Codable, Equatable, Sendable {
    public enum OpenResult: Equatable, Sendable {
        case nothing
        case opened
        case exploded(Int)
    }

    public let puzzle: MinesweeperPuzzle
    public private(set) var opened: Set<Int> = []
    public private(set) var flags: Set<Int> = []
    public var cursor: Int
    public private(set) var elapsed: TimeInterval = 0
    public private(set) var exploded: Int?

    public init(puzzle: MinesweeperPuzzle) {
        self.puzzle = puzzle
        cursor = puzzle.start
    }

    public var field: MinesweeperField { puzzle.field }
    /// Mines minus flags; negative when there are more flags than mines.
    public var minesLeft: Int { field.mines.count - flags.count }
    public var isWon: Bool { exploded == nil && opened.count == field.safeCount }
    /// The start cell is marked until the first cell is opened.
    public var showsStart: Bool { opened.isEmpty }

    public func isOpen(_ i: Int) -> Bool { opened.contains(i) }
    public func isFlagged(_ i: Int) -> Bool { flags.contains(i) }

    public mutating func moveCursor(dRow: Int, dCol: Int) {
        let row = min(max(cursor / field.cols + dRow, 0), field.rows - 1)
        let col = min(max(cursor % field.cols + dCol, 0), field.cols - 1)
        cursor = row * field.cols + col
    }

    /// Flags or unflags a closed cell. Returns false for an open cell.
    @discardableResult
    public mutating func toggleFlag(_ i: Int) -> Bool {
        guard !opened.contains(i) else { return false }
        if flags.remove(i) == nil { flags.insert(i) }
        return true
    }

    /// Opens a closed, unflagged cell, or chords on an open number whose flags
    /// match it (opening every other closed neighbour). Opening a mine explodes.
    public mutating func open(_ i: Int) -> OpenResult {
        if opened.contains(i) { return chord(i) }
        guard !flags.contains(i) else { return .nothing }
        return reveal([i])
    }

    private mutating func chord(_ i: Int) -> OpenResult {
        let n = field.number(at: i)
        let around = field.neighbors(of: i)
        guard n > 0, around.filter(flags.contains).count == n else { return .nothing }
        return reveal(around.filter { !opened.contains($0) && !flags.contains($0) })
    }

    /// Opens `cells`, spreading out from zeros. The first mine among them explodes.
    private mutating func reveal(_ cells: [Int]) -> OpenResult {
        guard !cells.isEmpty else { return .nothing }
        if let mine = cells.first(where: field.isMine) {
            exploded = mine
            return .exploded(mine)
        }
        var stack = cells
        for c in cells { opened.insert(c) }
        while let c = stack.popLast() {
            guard field.number(at: c) == 0 else { continue }
            for n in field.neighbors(of: c) where !opened.contains(n) && !flags.contains(n) {
                opened.insert(n)
                stack.append(n)
            }
        }
        return .opened
    }

    public mutating func addTime(_ seconds: TimeInterval) {
        elapsed += seconds
    }
}
