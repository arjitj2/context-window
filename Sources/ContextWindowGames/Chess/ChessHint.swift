/// A nudge toward the next solution move: the first `?` names the piece to
/// move ("Move your knight"), a second lights up its square and where it goes.
public struct ChessHint: Equatable, Sendable {
    public let text: String
    /// The piece's square and its target.
    public let cells: Set<Int>

    public init(text: String, cells: Set<Int>) {
        self.text = text
        self.cells = cells
    }

    /// The hint for `board`'s next solution move; nil once it's solved.
    public static func next(for board: ChessBoard) -> ChessHint? {
        guard let move = board.expected, let piece = board.position[move.from] else { return nil }
        return ChessHint(text: "Move your \(piece.kind.rawValue)", cells: [move.from, move.to])
    }
}
