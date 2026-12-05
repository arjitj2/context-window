import Foundation

/// A puzzle being played: the player's entries and pencil marks over the
/// clues, a cursor, the time spent, and undo/redo history.
public struct SudokuBoard: Codable, Equatable, Sendable {
    /// The most moves undo can go back.
    public static let historyLimit = 200

    public let puzzle: SudokuPuzzle
    /// The cell under the cursor, 0–80 in row-major order.
    public var cursor: Int = 0
    public private(set) var elapsed: TimeInterval = 0

    /// The player's digit per cell, `0` for none (always `0` on clues).
    private var entries: [Int]
    /// Pencil marks per cell as a bitmask: bit `d` set means mark `d`.
    private var marks: [UInt16]
    private var undoStack: [Step] = []
    private var redoStack: [Step] = []

    /// One cell's entry and marks before and after a move.
    struct CellChange: Codable, Equatable, Sendable {
        let index: Int
        let entryBefore: Int
        let marksBefore: UInt16
        let entryAfter: Int
        let marksAfter: UInt16
    }

    /// One undoable move: every cell it touched.
    struct Step: Codable, Equatable, Sendable {
        let changes: [CellChange]
    }

    public init(puzzle: SudokuPuzzle) {
        self.puzzle = puzzle
        entries = Array(repeating: 0, count: 81)
        marks = Array(repeating: 0, count: 81)
    }

    // MARK: Reading

    /// The clue or entry at `i`, `0` when empty.
    public func value(at i: Int) -> Int {
        let clue = puzzle.clues[i]
        return clue != 0 ? clue : entries[i]
    }

    public func isClue(_ i: Int) -> Bool { puzzle.clues[i] != 0 }

    public func marks(at i: Int) -> Set<Int> {
        let mask = marks[i]
        return Set((1...9).filter { mask & (1 << $0) != 0 })
    }

    /// Non-clue cells whose value repeats among their peers.
    public var clashes: Set<Int> {
        var result: Set<Int> = []
        for i in 0..<81 where !isClue(i) {
            let v = value(at: i)
            guard v != 0 else { continue }
            if SudokuGrid.peers(of: i).contains(where: { value(at: $0) == v }) {
                result.insert(i)
            }
        }
        return result
    }

    public var emptyCount: Int { (0..<81).count { value(at: $0) == 0 } }

    /// Every cell filled and no rule broken.
    public var isSolved: Bool { emptyCount == 0 && clashes.isEmpty }

    // MARK: Moves

    /// Moves the cursor, stopping at the edges.
    public mutating func moveCursor(dRow: Int, dCol: Int) {
        let row = min(max(cursor / 9 + dRow, 0), 8)
        let col = min(max(cursor % 9 + dCol, 0), 8)
        cursor = row * 9 + col
    }

    /// Places `digit` at the cursor. The same digit as the entry clears it;
    /// otherwise the entry is set, the cell's marks cleared and `digit`
    /// removed from its peers' marks. Does nothing on a clue.
    public mutating func place(_ digit: Int) {
        let i = cursor
        guard (1...9).contains(digit), !isClue(i) else { return }
        var changed = entries
        var changedMarks = marks
        if entries[i] == digit {
            changed[i] = 0
        } else {
            changed[i] = digit
            changedMarks[i] = 0
            let bit = UInt16(1) << digit
            for p in SudokuGrid.peers(of: i) { changedMarks[p] &= ~bit }
        }
        commit(entries: changed, marks: changedMarks)
    }

    /// Toggles pencil mark `digit` at the cursor, only on an empty non-clue cell.
    public mutating func toggleMark(_ digit: Int) {
        let i = cursor
        guard (1...9).contains(digit), !isClue(i), entries[i] == 0 else { return }
        var changedMarks = marks
        changedMarks[i] ^= UInt16(1) << digit
        commit(entries: entries, marks: changedMarks)
    }

    /// Removes the entry at the cursor, or all its marks if there's no entry.
    public mutating func clear() {
        let i = cursor
        guard !isClue(i) else { return }
        var changed = entries
        var changedMarks = marks
        if entries[i] != 0 { changed[i] = 0 } else { changedMarks[i] = 0 }
        commit(entries: changed, marks: changedMarks)
    }

    @discardableResult
    public mutating func undo() -> Bool {
        guard let step = undoStack.popLast() else { return false }
        for c in step.changes {
            entries[c.index] = c.entryBefore
            marks[c.index] = c.marksBefore
        }
        redoStack.append(step)
        return true
    }

    @discardableResult
    public mutating func redo() -> Bool {
        guard let step = redoStack.popLast() else { return false }
        for c in step.changes {
            entries[c.index] = c.entryAfter
            marks[c.index] = c.marksAfter
        }
        undoStack.append(step)
        return true
    }

    public mutating func addTime(_ seconds: TimeInterval) {
        elapsed += seconds
    }

    /// Records the cells that differ as one undo step and applies them.
    private mutating func commit(entries newEntries: [Int], marks newMarks: [UInt16]) {
        let changes = (0..<81).compactMap { i -> CellChange? in
            guard entries[i] != newEntries[i] || marks[i] != newMarks[i] else { return nil }
            return CellChange(index: i, entryBefore: entries[i], marksBefore: marks[i],
                              entryAfter: newEntries[i], marksAfter: newMarks[i])
        }
        guard !changes.isEmpty else { return }
        entries = newEntries
        marks = newMarks
        undoStack.append(Step(changes: changes))
        if undoStack.count > Self.historyLimit {
            undoStack.removeFirst(undoStack.count - Self.historyLimit)
        }
        redoStack.removeAll()
    }
}
