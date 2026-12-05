import Foundation

/// A finished puzzle: its level and how long it took.
public struct SolveSummary: Codable, Equatable, Sendable {
    public let level: SudokuLevel
    public let time: TimeInterval

    public init(level: SudokuLevel, time: TimeInterval) {
        self.level = level
        self.time = time
    }
}

/// Sudoku's screens and play rules: the level picker, the board, and the
/// abandon confirmation, plus the idle-aware timer.
public struct SudokuSession: Codable, Equatable, Sendable {
    public enum Screen: Codable, Equatable, Sendable {
        case picker(justSolved: SolveSummary?)
        case playing
        case confirmingAbandon
    }

    public enum Outcome: Equatable, Sendable {
        case none
        case changed
        case needPuzzle(SudokuLevel)
        case solved(SolveSummary)
        case abandoned
    }

    /// The timer stops this long after the last input.
    public static let idleCutoff: TimeInterval = 60

    public private(set) var screen: Screen = .picker(justSolved: nil)
    public private(set) var board: SudokuBoard?
    /// When `handle` was last called. Runtime only: not saved, not compared.
    private var lastInput: Date?
    /// The nudge `?` asked for, kept until the board changes. Runtime only:
    /// not saved, not compared, never counted.
    public private(set) var hint: SudokuHint?
    /// A second `?` lit up the hint's cells.
    public private(set) var hintHighlighted = false

    private enum CodingKeys: String, CodingKey {
        case screen, board
    }

    public init() {}

    public static func == (lhs: SudokuSession, rhs: SudokuSession) -> Bool {
        lhs.screen == rhs.screen && lhs.board == rhs.board
    }

    /// The nudge to show in place of the keys line: while playing, after `?`.
    public var nudge: String? { screen == .playing ? hint?.text : nil }

    /// The cells to light up: after a second `?`, while the nudge shows.
    public var highlightedCells: Set<Int> {
        guard nudge != nil, hintHighlighted, let hint else { return [] }
        return hint.cells
    }

    public mutating func start(_ puzzle: SudokuPuzzle) {
        dropHint()
        board = SudokuBoard(puzzle: puzzle)
        screen = .playing
    }

    public mutating func handle(_ input: SudokuInput, now: Date) -> Outcome {
        lastInput = now
        switch screen {
        case .picker:
            if case .digit(let n) = input, let level = Self.levels[n] { return .needPuzzle(level) }
            return .none
        case .confirmingAbandon:
            if input == .abandon {
                dropHint()
                board = nil
                screen = .picker(justSolved: nil)
                return .abandoned
            }
            screen = .playing
            return .changed
        case .playing:
            guard var b = board else { return .none }
            if input == .abandon {
                screen = .confirmingAbandon
                return .changed
            }
            if input == .hint {
                // Shows the nudge, then the highlight. The board itself doesn't change.
                if hint == nil {
                    hint = SudokuHint.next(for: b)
                } else {
                    hintHighlighted = true
                }
                return .none
            }
            let before = b
            switch input {
            case .move(let dRow, let dCol): b.moveCursor(dRow: dRow, dCol: dCol)
            case .click(let cell): if (0..<81).contains(cell) { b.cursor = cell }
            case .digit(let d): b.place(d)
            case .mark(let d): b.toggleMark(d)
            case .clear: b.clear()
            case .undo: b.undo()
            case .redo: b.redo()
            case .abandon, .hint: break
            }
            // Filling, erasing, a note, undo or redo that changed the board
            // takes the hint down; moving the cursor keeps it.
            switch input {
            case .move, .click: break
            default: if b != before { dropHint() }
            }
            if b.isSolved {
                let summary = SolveSummary(level: b.puzzle.level, time: b.elapsed)
                board = nil
                screen = .picker(justSolved: summary)
                return .solved(summary)
            }
            board = b
            return b == before ? .none : .changed
        }
    }

    /// Counts as input for the timer without changing anything: the panel took
    /// the keyboard on Sudoku, or a key or click arrived that the board doesn't use.
    public mutating func noteActivity(now: Date) {
        lastInput = now
    }

    /// Takes down the abandon confirmation without abandoning (the panel hid,
    /// the game switched, or a panel key was pressed). Returns true if it was up.
    @discardableResult
    public mutating func cancelAbandon() -> Bool {
        guard screen == .confirmingAbandon else { return false }
        screen = .playing
        return true
    }

    /// Adds `seconds` to the board's time while playing and within
    /// `idleCutoff` of the last input.
    public mutating func tick(_ seconds: TimeInterval, now: Date) {
        guard screen == .playing, let last = lastInput,
              now.timeIntervalSince(last) <= Self.idleCutoff else { return }
        board?.addTime(seconds)
    }

    private mutating func dropHint() {
        hint = nil
        hintHighlighted = false
    }

    private static let levels: [Int: SudokuLevel] = [1: .easy, 2: .medium, 3: .hard]
}
