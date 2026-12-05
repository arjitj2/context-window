import Foundation

/// How hard a puzzle is, by its Lichess rating: easy below 1200, medium
/// 1200–1699, hard 1700–2199. Ordered easy < medium < hard.
public enum ChessLevel: String, Codable, CaseIterable, Comparable, Sendable {
    case easy, medium, hard

    /// The key that starts this level on the picker (1, 2, 3).
    public var number: Int {
        switch self {
        case .easy: 1
        case .medium: 2
        case .hard: 3
        }
    }

    public init?(number: Int) {
        guard let level = Self.allCases.first(where: { $0.number == number }) else { return nil }
        self = level
    }

    public static func < (lhs: ChessLevel, rhs: ChessLevel) -> Bool { lhs.number < rhs.number }
}

/// One Lichess puzzle: a position and its solution line. The first move in
/// `moves` is the opponent's; the player answers with every other move after it.
/// A puzzle always replays legally from its FEN (the initializer checks).
public struct ChessPuzzle: Codable, Equatable, Sendable {
    public let id: String
    public let fen: String
    public let moves: [ChessMove]
    public let rating: Int
    public let level: ChessLevel

    /// Nil unless the FEN parses and `moves` (an even number, at least two)
    /// replay legally from it.
    public init?(id: String, fen: String, moves: [ChessMove], rating: Int, level: ChessLevel) {
        guard moves.count >= 2, moves.count % 2 == 0, var position = ChessPosition(fen: fen) else { return nil }
        for move in moves {
            guard position.isLegal(move) else { return nil }
            position = position.applying(move)
        }
        self.id = id
        self.fen = fen
        self.moves = moves
        self.rating = rating
        self.level = level
    }

    private enum CodingKeys: String, CodingKey { case id, fen, moves, rating, level }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let puzzle = ChessPuzzle(id: try c.decode(String.self, forKey: .id), fen: try c.decode(String.self, forKey: .fen),
                                       moves: try c.decode([ChessMove].self, forKey: .moves),
                                       rating: try c.decode(Int.self, forKey: .rating),
                                       level: try c.decode(ChessLevel.self, forKey: .level)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Puzzle doesn't replay"))
        }
        self = puzzle
    }

    /// The position the puzzle starts from, before the opponent's first move.
    public var start: ChessPosition { ChessPosition(fen: fen)! }

    /// The side the player plays: the one to move after the opponent's first move.
    public var player: ChessColor { start.sideToMove.opposite }
}

/// The shipped puzzles (`chess-puzzles.txt`, built by
/// `scripts/select-chess-puzzles.py`): one puzzle per line,
/// `level,PuzzleId,FEN,Moves,Rating`, with `#` comment lines. Lines that
/// don't parse or don't replay legally are skipped.
public struct ChessPuzzleSet: Sendable {
    public enum LoadError: Error { case notText }

    public static let fileName = "chess-puzzles.txt"

    public let puzzles: [ChessPuzzle]
    private let byLevel: [ChessLevel: [ChessPuzzle]]
    private let byID: [String: ChessPuzzle]

    public init(puzzles: [ChessPuzzle]) {
        self.puzzles = puzzles
        byLevel = Dictionary(grouping: puzzles, by: \.level)
        byID = Dictionary(puzzles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    public init(data: Data) throws {
        guard let text = String(data: data, encoding: .utf8) else { throw LoadError.notText }
        self.init(puzzles: text.split(whereSeparator: \.isNewline).compactMap(Self.parse))
    }

    public init(contentsOf url: URL) throws {
        try self.init(data: Data(contentsOf: url))
    }

    public func puzzles(_ level: ChessLevel) -> [ChessPuzzle] { byLevel[level] ?? [] }

    public func puzzle(id: String) -> ChessPuzzle? { byID[id] }

    /// One line of the file, or nil for a comment or a bad line.
    public static func parse<S: StringProtocol>(_ line: S) -> ChessPuzzle? {
        if line.hasPrefix("#") { return nil }
        let fields = line.split(separator: ",", omittingEmptySubsequences: false)
        guard fields.count == 5, let level = ChessLevel(rawValue: String(fields[0])),
              let rating = Int(fields[4]) else { return nil }
        let moves = fields[3].split(separator: " ").compactMap { ChessMove(uci: $0) }
        guard moves.count == fields[3].split(separator: " ").count else { return nil }
        return ChessPuzzle(id: String(fields[1]), fen: String(fields[2]), moves: moves, rating: rating, level: level)
    }
}
