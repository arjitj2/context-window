public enum ChessColor: String, Codable, Sendable {
    case white, black

    public var opposite: ChessColor { self == .white ? .black : .white }
}

public enum ChessPieceKind: String, CaseIterable, Sendable {
    case pawn, knight, bishop, rook, queen, king

    /// The FEN and UCI letter, lowercase: p n b r q k.
    public var letter: Character {
        switch self {
        case .pawn: "p"
        case .knight: "n"
        case .bishop: "b"
        case .rook: "r"
        case .queen: "q"
        case .king: "k"
        }
    }

    public init?(letter: Character) {
        guard let kind = Self.allCases.first(where: { $0.letter == Character(letter.lowercased()) }) else { return nil }
        self = kind
    }
}

public struct ChessPiece: Hashable, Sendable {
    public let color: ChessColor
    public let kind: ChessPieceKind

    public init(_ color: ChessColor, _ kind: ChessPieceKind) {
        self.color = color
        self.kind = kind
    }

    /// FEN letter: uppercase for white, lowercase for black.
    public init?(fenLetter: Character) {
        guard let kind = ChessPieceKind(letter: fenLetter) else { return nil }
        self.init(fenLetter.isUppercase ? .white : .black, kind)
    }

    public var fenLetter: Character {
        color == .white ? Character(kind.letter.uppercased()) : kind.letter
    }
}

/// Squares are 0–63: `rank * 8 + file`, so a1 is 0, h1 is 7 and h8 is 63.
public enum ChessSquare {
    public static func file(_ square: Int) -> Int { square % 8 }
    public static func rank(_ square: Int) -> Int { square / 8 }

    /// The square at `file`, `rank` (both 0–7), or nil off the board.
    public static func at(file: Int, rank: Int) -> Int? {
        (0..<8).contains(file) && (0..<8).contains(rank) ? rank * 8 + file : nil
    }

    /// "e4" for 28.
    public static func name(_ square: Int) -> String {
        let files = Array("abcdefgh")
        return "\(files[file(square)])\(rank(square) + 1)"
    }

    /// 28 for "e4".
    public static func parse<S: StringProtocol>(_ name: S) -> Int? {
        let chars = Array(name)
        guard chars.count == 2, let f = "abcdefgh".firstIndex(of: chars[0]),
              let r = chars[1].wholeNumberValue, (1...8).contains(r) else { return nil }
        return (r - 1) * 8 + "abcdefgh".distance(from: "abcdefgh".startIndex, to: f)
    }
}

/// One move, from square to square, with the piece a pawn promotes to.
/// Castling is the king's two-square move.
public struct ChessMove: Hashable, Sendable, Codable, CustomStringConvertible {
    public let from: Int
    public let to: Int
    public let promotion: ChessPieceKind?

    public init(from: Int, to: Int, promotion: ChessPieceKind? = nil) {
        self.from = from
        self.to = to
        self.promotion = promotion
    }

    /// Long algebraic as UCI writes it: "e2e4", "e7e8q".
    public init?<S: StringProtocol>(uci: S) {
        let s = Array(uci)
        guard s.count == 4 || s.count == 5,
              let from = ChessSquare.parse(String(s[0..<2])),
              let to = ChessSquare.parse(String(s[2..<4])) else { return nil }
        var promotion: ChessPieceKind?
        if s.count == 5 {
            guard let kind = ChessPieceKind(letter: s[4]), [.knight, .bishop, .rook, .queen].contains(kind) else { return nil }
            promotion = kind
        }
        self.init(from: from, to: to, promotion: promotion)
    }

    public var uci: String {
        ChessSquare.name(from) + ChessSquare.name(to) + (promotion.map { String($0.letter) } ?? "")
    }

    public var description: String { uci }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let move = ChessMove(uci: text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad move \(text)"))
        }
        self = move
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(uci)
    }
}

/// A chess position as FEN describes it, with full legal move generation:
/// checks, pins, castling, en passant and promotion.
public struct ChessPosition: Equatable, Sendable {
    public struct Castling: OptionSet, Hashable, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        public static let whiteKing = Castling(rawValue: 1)
        public static let whiteQueen = Castling(rawValue: 2)
        public static let blackKing = Castling(rawValue: 4)
        public static let blackQueen = Castling(rawValue: 8)
    }

    public private(set) var squares: [ChessPiece?]
    public private(set) var sideToMove: ChessColor
    public private(set) var castling: Castling
    /// The square a pawn may capture onto en passant (FEN's fourth field).
    public private(set) var enPassant: Int?
    public private(set) var halfmoveClock: Int
    public private(set) var fullmoveNumber: Int

    public static let startFEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

    /// Parses a FEN. The move counters may be left out. Nil if it isn't a
    /// position with exactly one king of each color.
    public init?(fen: String) {
        let fields = fen.split(separator: " ")
        guard fields.count >= 4 else { return nil }
        var squares = [ChessPiece?](repeating: nil, count: 64)
        let ranks = fields[0].split(separator: "/", omittingEmptySubsequences: false)
        guard ranks.count == 8 else { return nil }
        for (i, row) in ranks.enumerated() {
            let rank = 7 - i
            var file = 0
            for ch in row {
                if let n = ch.wholeNumberValue, (1...8).contains(n) {
                    file += n
                } else if let piece = ChessPiece(fenLetter: ch), file < 8 {
                    squares[rank * 8 + file] = piece
                    file += 1
                } else {
                    return nil
                }
                if file > 8 { return nil }
            }
            guard file == 8 else { return nil }
        }
        switch fields[1] {
        case "w": sideToMove = .white
        case "b": sideToMove = .black
        default: return nil
        }
        var castling: Castling = []
        if fields[2] != "-" {
            for ch in fields[2] {
                switch ch {
                case "K": castling.insert(.whiteKing)
                case "Q": castling.insert(.whiteQueen)
                case "k": castling.insert(.blackKing)
                case "q": castling.insert(.blackQueen)
                default: return nil
                }
            }
        }
        if fields[3] == "-" {
            enPassant = nil
        } else {
            guard let ep = ChessSquare.parse(fields[3]) else { return nil }
            enPassant = ep
        }
        halfmoveClock = fields.count > 4 ? Int(fields[4]) ?? 0 : 0
        fullmoveNumber = fields.count > 5 ? Int(fields[5]) ?? 1 : 1
        self.squares = squares
        self.castling = castling
        for color in [ChessColor.white, .black] {
            guard squares.filter({ $0 == ChessPiece(color, .king) }).count == 1 else { return nil }
        }
    }

    public var fen: String {
        var rows: [String] = []
        for rank in stride(from: 7, through: 0, by: -1) {
            var row = "", empty = 0
            for file in 0..<8 {
                if let piece = squares[rank * 8 + file] {
                    if empty > 0 { row += "\(empty)"; empty = 0 }
                    row.append(piece.fenLetter)
                } else {
                    empty += 1
                }
            }
            if empty > 0 { row += "\(empty)" }
            rows.append(row)
        }
        var rights = ""
        if castling.contains(.whiteKing) { rights += "K" }
        if castling.contains(.whiteQueen) { rights += "Q" }
        if castling.contains(.blackKing) { rights += "k" }
        if castling.contains(.blackQueen) { rights += "q" }
        return [rows.joined(separator: "/"), sideToMove == .white ? "w" : "b", rights.isEmpty ? "-" : rights,
                enPassant.map(ChessSquare.name) ?? "-", "\(halfmoveClock)", "\(fullmoveNumber)"].joined(separator: " ")
    }

    public subscript(square: Int) -> ChessPiece? { squares[square] }

    public func kingSquare(_ color: ChessColor) -> Int? {
        squares.firstIndex(of: ChessPiece(color, .king))
    }

    /// The side to move is in check.
    public var isCheck: Bool {
        guard let king = kingSquare(sideToMove) else { return false }
        return isAttacked(king, by: sideToMove.opposite)
    }

    public var isCheckmate: Bool { isCheck && legalMoves().isEmpty }
    public var isStalemate: Bool { !isCheck && legalMoves().isEmpty }

    // MARK: Moves

    public func legalMoves() -> [ChessMove] {
        var moves: [ChessMove] = []
        for square in 0..<64 where squares[square]?.color == sideToMove {
            pseudoMoves(from: square, into: &moves)
        }
        return moves.filter(leavesKingSafe)
    }

    public func legalMoves(from square: Int) -> [ChessMove] {
        guard (0..<64).contains(square), squares[square]?.color == sideToMove else { return [] }
        var moves: [ChessMove] = []
        pseudoMoves(from: square, into: &moves)
        return moves.filter(leavesKingSafe)
    }

    public func isLegal(_ move: ChessMove) -> Bool {
        legalMoves(from: move.from).contains(move)
    }

    /// The position after `move`, which should be legal.
    public func applying(_ move: ChessMove) -> ChessPosition {
        var next = self
        guard let piece = squares[move.from] else { return next }
        let captured = squares[move.to]
        let fromFile = ChessSquare.file(move.from), fromRank = ChessSquare.rank(move.from)
        let toFile = ChessSquare.file(move.to)
        next.squares[move.from] = nil
        if piece.kind == .pawn, move.to == enPassant, captured == nil, toFile != fromFile {
            next.squares[fromRank * 8 + toFile] = nil
        }
        next.squares[move.to] = move.promotion.map { ChessPiece(piece.color, $0) } ?? piece
        if piece.kind == .king, abs(toFile - fromFile) == 2 {
            let base = fromRank * 8
            let (rookFrom, rookTo) = toFile == 6 ? (base + 7, base + 5) : (base, base + 3)
            next.squares[rookTo] = next.squares[rookFrom]
            next.squares[rookFrom] = nil
        }
        if piece.kind == .king {
            next.castling.subtract(piece.color == .white ? [.whiteKing, .whiteQueen] : [.blackKing, .blackQueen])
        }
        for square in [move.from, move.to] {
            switch square {
            case 0: next.castling.remove(.whiteQueen)
            case 7: next.castling.remove(.whiteKing)
            case 56: next.castling.remove(.blackQueen)
            case 63: next.castling.remove(.blackKing)
            default: break
            }
        }
        next.enPassant = piece.kind == .pawn && abs(move.to - move.from) == 16 ? (move.from + move.to) / 2 : nil
        next.halfmoveClock = piece.kind == .pawn || captured != nil ? 0 : halfmoveClock + 1
        if sideToMove == .black { next.fullmoveNumber += 1 }
        next.sideToMove = sideToMove.opposite
        return next
    }

    /// Leaf nodes of the legal move tree `depth` plies deep.
    public func perft(_ depth: Int) -> Int {
        if depth == 0 { return 1 }
        let moves = legalMoves()
        if depth == 1 { return moves.count }
        return moves.reduce(0) { $0 + applying($1).perft(depth - 1) }
    }

    /// Is `square` attacked by any piece of `color`?
    public func isAttacked(_ square: Int, by color: ChessColor) -> Bool {
        let f = ChessSquare.file(square), r = ChessSquare.rank(square)
        let pawnRank = color == .white ? r - 1 : r + 1
        for df in [-1, 1] {
            if let s = ChessSquare.at(file: f + df, rank: pawnRank), squares[s] == ChessPiece(color, .pawn) { return true }
        }
        for (df, dr) in Self.knightSteps {
            if let s = ChessSquare.at(file: f + df, rank: r + dr), squares[s] == ChessPiece(color, .knight) { return true }
        }
        for (df, dr) in Self.kingSteps {
            if let s = ChessSquare.at(file: f + df, rank: r + dr), squares[s] == ChessPiece(color, .king) { return true }
        }
        for (dirs, kind) in [(Self.diagonals, ChessPieceKind.bishop), (Self.straights, .rook)] {
            for (df, dr) in dirs {
                var cf = f + df, cr = r + dr
                while let s = ChessSquare.at(file: cf, rank: cr) {
                    if let piece = squares[s] {
                        if piece.color == color, piece.kind == kind || piece.kind == .queen { return true }
                        break
                    }
                    cf += df
                    cr += dr
                }
            }
        }
        return false
    }

    private func leavesKingSafe(_ move: ChessMove) -> Bool {
        let next = applying(move)
        guard let king = next.kingSquare(sideToMove) else { return false }
        return !next.isAttacked(king, by: sideToMove.opposite)
    }

    private func pseudoMoves(from square: Int, into moves: inout [ChessMove]) {
        guard let piece = squares[square] else { return }
        let f = ChessSquare.file(square), r = ChessSquare.rank(square)
        let color = piece.color
        func add(_ to: Int) { moves.append(ChessMove(from: square, to: to)) }
        func step(_ steps: [(Int, Int)]) {
            for (df, dr) in steps {
                if let s = ChessSquare.at(file: f + df, rank: r + dr), squares[s]?.color != color { add(s) }
            }
        }
        func slide(_ dirs: [(Int, Int)]) {
            for (df, dr) in dirs {
                var cf = f + df, cr = r + dr
                while let s = ChessSquare.at(file: cf, rank: cr) {
                    if let other = squares[s] {
                        if other.color != color { add(s) }
                        break
                    }
                    add(s)
                    cf += df
                    cr += dr
                }
            }
        }
        switch piece.kind {
        case .pawn:
            let dir = color == .white ? 1 : -1
            let startRank = color == .white ? 1 : 6
            let lastRank = color == .white ? 7 : 0
            func addPawn(_ to: Int) {
                if ChessSquare.rank(to) == lastRank {
                    for kind in [ChessPieceKind.queen, .rook, .bishop, .knight] {
                        moves.append(ChessMove(from: square, to: to, promotion: kind))
                    }
                } else {
                    add(to)
                }
            }
            if let one = ChessSquare.at(file: f, rank: r + dir), squares[one] == nil {
                addPawn(one)
                if r == startRank, let two = ChessSquare.at(file: f, rank: r + 2 * dir), squares[two] == nil { add(two) }
            }
            for df in [-1, 1] {
                guard let s = ChessSquare.at(file: f + df, rank: r + dir) else { continue }
                if let other = squares[s], other.color != color {
                    addPawn(s)
                } else if squares[s] == nil, s == enPassant {
                    add(s)
                }
            }
        case .knight: step(Self.knightSteps)
        case .bishop: slide(Self.diagonals)
        case .rook: slide(Self.straights)
        case .queen: slide(Self.diagonals + Self.straights)
        case .king:
            step(Self.kingSteps)
            addCastling(from: square, color: color, into: &moves)
        }
    }

    private func addCastling(from square: Int, color: ChessColor, into moves: inout [ChessMove]) {
        let home = color == .white ? 4 : 60
        guard square == home else { return }
        let enemy = color.opposite
        let (kingSide, queenSide): (Castling, Castling) = color == .white ? (.whiteKing, .whiteQueen) : (.blackKing, .blackQueen)
        let rook = ChessPiece(color, .rook)
        if castling.contains(kingSide), squares[home + 3] == rook, squares[home + 1] == nil, squares[home + 2] == nil,
           ![home, home + 1, home + 2].contains(where: { isAttacked($0, by: enemy) }) {
            moves.append(ChessMove(from: home, to: home + 2))
        }
        if castling.contains(queenSide), squares[home - 4] == rook,
           squares[home - 1] == nil, squares[home - 2] == nil, squares[home - 3] == nil,
           ![home, home - 1, home - 2].contains(where: { isAttacked($0, by: enemy) }) {
            moves.append(ChessMove(from: home, to: home - 2))
        }
    }

    private static let knightSteps = [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)]
    private static let kingSteps = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
    private static let diagonals = [(1, 1), (1, -1), (-1, 1), (-1, -1)]
    private static let straights = [(1, 0), (-1, 0), (0, 1), (0, -1)]
}
