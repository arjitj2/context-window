/// A puzzle being played: the position, the moves made so far, the cursor and
/// the picked-up piece.
///
/// The opponent's first move is played on creation. Each player move is
/// judged against the solution: the solution move, or any move that gives
/// checkmate, is accepted. The opponent's reply waits until `playReply()`
/// (the game plays it after a short pause, so the player sees what happened). A legal
/// move that's neither is "not it": the board stays as it was and the puzzle
/// is marked missed. A move that isn't legal isn't made.
///
/// The player's color is at the bottom of the screen (`flipped` for black);
/// the cursor moves in screen directions.
public struct ChessBoard: Codable, Equatable, Sendable {
    public enum MoveResult: Equatable, Sendable {
        /// Not a legal move (or no piece of the player's on `from`): nothing happens.
        case illegal
        /// Legal, but not the solution: the board stays, the puzzle is missed.
        case notIt
        /// Right; the opponent's reply is pending (`pendingReply`).
        case correct
        /// Right, and the puzzle is done.
        case solved
    }

    public let puzzle: ChessPuzzle
    /// Every move made from the puzzle's FEN, the opponent's included.
    public private(set) var played: [ChessMove]
    /// A legal wrong move was tried: the puzzle no longer counts as solved first try.
    public private(set) var missed = false
    /// `?` was used on this puzzle: it no longer counts as solved first try.
    public private(set) var hinted = false
    public private(set) var position: ChessPosition
    /// A square, 0–63 (a1 is 0).
    public private(set) var cursor: Int
    /// The picked-up square: one of the player's pieces.
    public private(set) var selected: Int?
    public private(set) var isSolved = false

    public init(puzzle: ChessPuzzle) {
        self.puzzle = puzzle
        let first = puzzle.moves[0]
        position = puzzle.start.applying(first)
        played = [first]
        cursor = position.kingSquare(position.sideToMove) ?? 0
    }

    public var player: ChessColor { puzzle.player }
    /// Black plays from the bottom: rank 8 is drawn at the bottom, file h on the left.
    public var flipped: Bool { player == .black }
    public var lastMove: ChessMove? { played.last }
    /// The opponent's reply to the player's last move, not yet played.
    public var pendingReply: ChessMove? {
        !isSolved && played.count % 2 == 0 ? puzzle.moves[played.count] : nil
    }
    /// The solution move the player should find next; nil once solved or while a reply is pending.
    public var expected: ChessMove? { isSolved || pendingReply != nil ? nil : puzzle.moves[played.count] }
    /// Puzzle solved with no miss and no hint.
    public var firstTry: Bool { !missed && !hinted }

    /// Where the picked-up piece can go.
    public var targets: Set<Int> {
        guard let selected else { return [] }
        return Set(position.legalMoves(from: selected).map(\.to))
    }

    /// The king of the side to move, when it's in check.
    public var checkedKing: Int? {
        position.isCheck ? position.kingSquare(position.sideToMove) : nil
    }

    // MARK: Screen layout

    /// The square drawn at screen `row`, `col` (0–7, top left first).
    public static func square(row: Int, col: Int, flipped: Bool) -> Int {
        flipped ? row * 8 + (7 - col) : (7 - row) * 8 + col
    }

    /// The screen row and column `square` is drawn at.
    public static func screen(_ square: Int, flipped: Bool) -> (row: Int, col: Int) {
        let f = ChessSquare.file(square), r = ChessSquare.rank(square)
        return flipped ? (r, 7 - f) : (7 - r, f)
    }

    // MARK: Cursor and selection

    /// Moves the cursor in screen directions (`dRow` 1 is down), stopping at the edges.
    public mutating func moveCursor(dRow: Int, dCol: Int) {
        let (row, col) = Self.screen(cursor, flipped: flipped)
        cursor = Self.square(row: min(max(row + dRow, 0), 7), col: min(max(col + dCol, 0), 7), flipped: flipped)
    }

    public mutating func setCursor(_ square: Int) {
        if (0..<64).contains(square) { cursor = square }
    }

    /// Whether `square` holds a piece the player can pick up.
    public func isOwnPiece(_ square: Int) -> Bool {
        !isSolved && pendingReply == nil && (0..<64).contains(square) && position[square]?.color == player
    }

    /// Picks up the piece on `square`, if it's the player's. Returns true if it did.
    @discardableResult
    public mutating func select(_ square: Int) -> Bool {
        guard isOwnPiece(square) else { return false }
        selected = square
        return true
    }

    public mutating func deselect() { selected = nil }

    public mutating func markHinted() { hinted = true }

    // MARK: Moves

    /// Tries the player's move `from` → `to`. A promotion takes the solution's
    /// piece when the squares match it, otherwise a queen. Any move clears the
    /// selection unless it's illegal.
    public mutating func play(from: Int, to: Int) -> MoveResult {
        guard !isSolved, let expected, isOwnPiece(from) else { return .illegal }
        let candidates = position.legalMoves(from: from).filter { $0.to == to }
        guard !candidates.isEmpty else { return .illegal }
        let move: ChessMove
        if candidates.count > 1 {
            let promotion = expected.from == from && expected.to == to ? expected.promotion : .queen
            move = candidates.first { $0.promotion == promotion } ?? candidates[0]
        } else {
            move = candidates[0]
        }
        selected = nil
        let next = position.applying(move)
        guard move == expected || next.isCheckmate else {
            missed = true
            return .notIt
        }
        apply(move, to: next)
        if move != expected || played.count == puzzle.moves.count {
            isSolved = true
            return .solved
        }
        return .correct
    }

    /// Plays the opponent's pending reply. Returns false if none was pending.
    @discardableResult
    public mutating func playReply() -> Bool {
        guard let reply = pendingReply else { return false }
        apply(reply, to: position.applying(reply))
        return true
    }

    private mutating func apply(_ move: ChessMove, to next: ChessPosition) {
        position = next
        played.append(move)
    }

    // MARK: Codable

    private enum CodingKeys: String, CodingKey { case puzzle, played, missed, hinted, cursor }

    /// Replays `played` from the puzzle's FEN; throws if it doesn't replay the
    /// way `play` would have left it.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var board = ChessBoard(puzzle: try c.decode(ChessPuzzle.self, forKey: .puzzle))
        let played = try c.decode([ChessMove].self, forKey: .played)
        guard played.first == board.played.first else { throw Self.corrupt(decoder) }
        // The player's moves are every other one after the first, each
        // replayed through `play`, then the reply after it if it was played.
        for i in stride(from: 1, to: played.count, by: 2) {
            let result = board.play(from: played[i].from, to: played[i].to)
            guard result == .correct || result == .solved, board.played[i] == played[i] else { throw Self.corrupt(decoder) }
            if i + 1 < played.count { board.playReply() }
        }
        guard board.played == played else { throw Self.corrupt(decoder) }
        board.missed = try c.decode(Bool.self, forKey: .missed)
        board.hinted = try c.decode(Bool.self, forKey: .hinted)
        if let cursor = try c.decodeIfPresent(Int.self, forKey: .cursor) { board.setCursor(cursor) }
        self = board
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(puzzle, forKey: .puzzle)
        try c.encode(played, forKey: .played)
        try c.encode(missed, forKey: .missed)
        try c.encode(hinted, forKey: .hinted)
        try c.encode(cursor, forKey: .cursor)
    }

    private static func corrupt(_ decoder: Decoder) -> DecodingError {
        .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Moves don't replay"))
    }
}
