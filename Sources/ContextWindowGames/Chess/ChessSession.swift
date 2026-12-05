/// A finished puzzle: which one, its level, and whether it was solved first try
/// (no wrong move, no hint).
public struct ChessSolveSummary: Codable, Equatable, Sendable {
    public let puzzleID: String
    public let level: ChessLevel
    public let firstTry: Bool

    public init(puzzleID: String, level: ChessLevel, firstTry: Bool) {
        self.puzzleID = puzzleID
        self.level = level
        self.firstTry = firstTry
    }
}

/// Chess's screens and play rules: the level picker, the board, the solved
/// board, and the abandon confirmation.
///
/// - Picker: 1–3 asks for a puzzle of that level.
/// - Playing: arrows move the cursor; `x` picks up the player's piece under it
///   or puts the picked-up piece down there; a click picks up a piece or moves
///   the picked-up one; `?` hints; 1–3 switch to a puzzle of that level, giving
///   this one up if it was touched; ⌘N asks to abandon, and ⌘N again abandons.
/// - Solved: the final position stays up; `x` or a click asks for the next
///   puzzle of the same level, 1–3 for that level, ⌘N goes to the picker.
public struct ChessSession: Codable, Equatable, Sendable {
    public enum Screen: Codable, Equatable, Sendable {
        case picker
        case playing
        case solved(ChessSolveSummary)
        case confirmingAbandon
    }

    public enum Outcome: Equatable, Sendable {
        case none
        case changed
        case needPuzzle(ChessLevel)
        case solved(ChessSolveSummary)
        /// An unsolved puzzle was given up.
        case abandoned(ChessLevel)
        /// 1–3 mid-puzzle: the board is gone and a puzzle of `to` is wanted.
        /// `gaveUp`: the dropped puzzle's level, if it had been touched (a move,
        /// a wrong move or a hint), so it ends the streak like abandoning.
        case switched(gaveUp: ChessLevel?, to: ChessLevel)
    }

    /// What the last move attempt got, shown on the status line until the next one.
    public enum Feedback: Equatable, Sendable {
        case notIt
    }

    public private(set) var screen: Screen = .picker
    public private(set) var board: ChessBoard?
    /// Runtime only: not saved, not compared.
    public private(set) var feedback: Feedback?
    /// The hint `?` asked for, kept until the position changes. Runtime only.
    public private(set) var hint: ChessHint?
    /// A second `?` lit up the hint's squares.
    public private(set) var hintHighlighted = false

    private enum CodingKeys: String, CodingKey {
        case screen, board
    }

    public init() {}

    public static func == (lhs: ChessSession, rhs: ChessSession) -> Bool {
        lhs.screen == rhs.screen && lhs.board == rhs.board
    }

    /// The nudge to show in place of the keys line: while playing, after `?`.
    public var nudge: String? { screen == .playing ? hint?.text : nil }

    /// The squares to light up: after a second `?`, while the nudge shows.
    public var highlightedSquares: Set<Int> {
        guard nudge != nil, hintHighlighted, let hint else { return [] }
        return hint.cells
    }

    public mutating func start(_ puzzle: ChessPuzzle) {
        dropHint()
        feedback = nil
        board = ChessBoard(puzzle: puzzle)
        screen = .playing
    }

    public mutating func handle(_ input: ChessInput) -> Outcome {
        switch screen {
        case .picker:
            if case .digit(let n) = input, let level = ChessLevel(number: n) { return .needPuzzle(level) }
            return .none
        case .solved(let summary):
            switch input {
            case .digit(let n): return ChessLevel(number: n).map(Outcome.needPuzzle) ?? .none
            case .pick, .click: return .needPuzzle(summary.level)
            case .abandon:
                board = nil
                screen = .picker
                return .changed
            case .move, .hint: return .none
            }
        case .confirmingAbandon:
            if input == .abandon, let level = board?.puzzle.level {
                dropHint()
                feedback = nil
                board = nil
                screen = .picker
                return .abandoned(level)
            }
            screen = .playing
            return .changed
        case .playing:
            guard var b = board else { return .none }
            // Acting on the board before the opponent's reply has shown plays it first.
            switch input {
            case .pick, .click, .hint: b.playReply()
            case .move, .digit, .abandon: break
            }
            switch input {
            case .abandon:
                screen = .confirmingAbandon
                return .changed
            case .hint:
                if hint == nil {
                    guard let next = ChessHint.next(for: b) else { return .none }
                    hint = next
                    b.markHinted()
                    board = b
                    return .changed
                }
                hintHighlighted = true
                return .changed
            case .digit(let n):
                guard let level = ChessLevel(number: n) else { return .none }
                let touched = b.played.count > 1 || b.missed || b.hinted
                dropHint()
                feedback = nil
                board = nil
                screen = .picker
                return .switched(gaveUp: touched ? b.puzzle.level : nil, to: level)
            case .move(let dRow, let dCol):
                let before = b
                b.moveCursor(dRow: dRow, dCol: dCol)
                board = b
                return b == before ? .none : .changed
            case .pick:
                return act(on: b.cursor, &b)
            case .click(let square):
                guard (0..<64).contains(square) else { return .none }
                b.setCursor(square)
                return act(on: square, &b, isClick: true)
            }
        }
    }

    /// `x` or a click on `square` while playing: pick up, put back, switch
    /// pieces, or try the move.
    private mutating func act(on square: Int, _ b: inout ChessBoard, isClick: Bool = false) -> Outcome {
        defer { board = b }
        guard let from = b.selected else {
            let before = b
            b.select(square)
            return b == before && !isClick ? .none : .changed
        }
        if square == from {
            b.deselect()
            return .changed
        }
        if b.isOwnPiece(square) {
            b.select(square)
            return .changed
        }
        switch b.play(from: from, to: square) {
        case .illegal:
            // An empty or enemy square the piece can't reach: put the piece back.
            b.deselect()
            return .changed
        case .notIt:
            feedback = .notIt
            return .changed
        case .correct:
            feedback = nil
            dropHint()
            return .changed
        case .solved:
            feedback = nil
            dropHint()
            let summary = ChessSolveSummary(puzzleID: b.puzzle.id, level: b.puzzle.level, firstTry: b.firstTry)
            screen = .solved(summary)
            return .solved(summary)
        }
    }

    /// Whether the opponent's reply to the player's last move is still to come.
    public var replyPending: Bool { board?.pendingReply != nil }

    /// Plays the opponent's pending reply. Returns false if none was pending.
    @discardableResult
    public mutating func playReply() -> Bool {
        guard var b = board, b.playReply() else { return false }
        board = b
        return true
    }

    /// Takes down the abandon confirmation without abandoning (the panel hid,
    /// the game switched, or a panel key was pressed). Returns true if it was up.
    @discardableResult
    public mutating func cancelAbandon() -> Bool {
        guard screen == .confirmingAbandon else { return false }
        screen = .playing
        return true
    }

    private mutating func dropHint() {
        hint = nil
        hintHighlighted = false
    }
}
