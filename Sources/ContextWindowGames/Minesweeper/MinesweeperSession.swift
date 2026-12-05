import Foundation

/// A cleared board: its level and how long it took.
public struct MinesweeperWin: Codable, Equatable, Sendable {
    public let level: MinesweeperLevel
    public let time: TimeInterval

    public init(level: MinesweeperLevel, time: TimeInterval) {
        self.level = level
        self.time = time
    }
}

/// Minesweeper's screens and play rules: the level picker, the board, the
/// abandon confirmation and the board after a mine, plus the idle-aware timer.
public struct MinesweeperSession: Codable, Equatable, Sendable {
    public enum Screen: Codable, Equatable, Sendable {
        case picker(justWon: MinesweeperWin?)
        case playing
        case confirmingAbandon
        /// A mine went off: the board shows every mine until the next key or click.
        case lost
    }

    public enum Outcome: Equatable, Sendable {
        case none
        case changed
        case needBoard(MinesweeperLevel)
        case won(MinesweeperWin)
        case lost(MinesweeperLevel)
        case abandoned
    }

    /// The timer stops this long after the last input.
    public static let idleCutoff: TimeInterval = 60

    public private(set) var screen: Screen = .picker(justWon: nil)
    public private(set) var board: MinesweeperBoard?
    /// When input last arrived. Runtime only: not saved, not compared.
    private var lastInput: Date?

    private enum CodingKeys: String, CodingKey {
        case screen, board
    }

    public init() {}

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.screen == rhs.screen && lhs.board == rhs.board
    }

    public mutating func start(_ puzzle: MinesweeperPuzzle) {
        board = MinesweeperBoard(puzzle: puzzle)
        screen = .playing
    }

    public mutating func handle(_ input: MinesweeperInput, now: Date) -> Outcome {
        lastInput = now
        switch screen {
        case .picker:
            if case .digit(let n) = input, let level = MinesweeperLevel(number: n) { return .needBoard(level) }
            return .none
        case .lost:
            // Any key or click leaves the lost board; 1-3 also start that level.
            board = nil
            screen = .picker(justWon: nil)
            if case .digit(let n) = input, let level = MinesweeperLevel(number: n) { return .needBoard(level) }
            return .changed
        case .confirmingAbandon:
            if input == .abandon {
                board = nil
                screen = .picker(justWon: nil)
                return .abandoned
            }
            screen = .playing
            return .changed
        case .playing:
            guard var b = board else { return .none }
            let before = b
            var result = MinesweeperBoard.OpenResult.nothing
            switch input {
            case .abandon:
                screen = .confirmingAbandon
                return .changed
            case .move(let dRow, let dCol): b.moveCursor(dRow: dRow, dCol: dCol)
            case .open: result = b.open(b.cursor)
            case .flag: b.toggleFlag(b.cursor)
            case .click(let cell):
                guard (0..<b.field.cellCount).contains(cell) else { return .none }
                b.cursor = cell
                result = b.open(cell)
            case .flagCell(let cell):
                guard (0..<b.field.cellCount).contains(cell) else { return .none }
                b.cursor = cell
                b.toggleFlag(cell)
            case .digit: break
            }
            board = b
            if case .exploded = result {
                screen = .lost
                return .lost(b.puzzle.level)
            }
            if b.isWon {
                let win = MinesweeperWin(level: b.puzzle.level, time: b.elapsed)
                board = nil
                screen = .picker(justWon: win)
                return .won(win)
            }
            return b == before ? .none : .changed
        }
    }

    /// Counts as input for the timer without changing anything.
    public mutating func noteActivity(now: Date) {
        lastInput = now
    }

    /// Takes down the abandon confirmation without abandoning. Returns true if it was up.
    @discardableResult
    public mutating func cancelAbandon() -> Bool {
        guard screen == .confirmingAbandon else { return false }
        screen = .playing
        return true
    }

    /// Adds `seconds` to the board's time while playing and within `idleCutoff` of the last input.
    public mutating func tick(_ seconds: TimeInterval, now: Date) {
        guard screen == .playing, let last = lastInput, now.timeIntervalSince(last) <= Self.idleCutoff else { return }
        board?.addTime(seconds)
    }
}
