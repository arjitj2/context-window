import Testing
@testable import ContextWindowGames

private func position(_ fen: String) throws -> ChessPosition { try #require(ChessPosition(fen: fen)) }
private func move(_ uci: String) throws -> ChessMove { try #require(ChessMove(uci: uci)) }

// MARK: FEN

@Test func parsesTheStartPosition() throws {
    let p = try position(ChessPosition.startFEN)
    #expect(p.sideToMove == .white)
    #expect(p.castling == [.whiteKing, .whiteQueen, .blackKing, .blackQueen])
    #expect(p.enPassant == nil)
    #expect(p[0] == ChessPiece(.white, .rook))
    #expect(p[4] == ChessPiece(.white, .king))
    #expect(p[60] == ChessPiece(.black, .king))
    #expect(p[ChessSquare.parse("d8")!] == ChessPiece(.black, .queen))
    #expect(p[28] == nil)
    #expect(p.fen == ChessPosition.startFEN)
}

@Test func roundTripsFENsWithEnPassantAndCounters() throws {
    let fen = "rnbqkbnr/ppp1p1pp/8/3pPp2/8/8/PPPP1PPP/RNBQKBNR w KQkq f6 0 3"
    let p = try position(fen)
    #expect(p.enPassant == ChessSquare.parse("f6"))
    #expect(p.halfmoveClock == 0 && p.fullmoveNumber == 3)
    #expect(p.fen == fen)
    #expect(try position("8/8/8/8/8/8/8/K6k b - -").fen == "8/8/8/8/8/8/8/K6k b - - 0 1")
}

@Test func rejectsBrokenFENs() {
    #expect(ChessPosition(fen: "") == nil)
    #expect(ChessPosition(fen: "8/8/8/8/8/8/8/8 w - - 0 1") == nil)                 // no kings
    #expect(ChessPosition(fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP w KQkq - 0 1") == nil) // seven ranks
    #expect(ChessPosition(fen: "9/8/8/8/8/8/8/K6k w - - 0 1") == nil)
    #expect(ChessPosition(fen: "8/8/8/8/8/8/8/K6k x - - 0 1") == nil)
    #expect(ChessPosition(fen: "8/8/8/8/8/8/8/K5xk w - - 0 1") == nil)
}

@Test func parsesSquaresAndMoves() throws {
    #expect(ChessSquare.parse("a1") == 0 && ChessSquare.parse("h8") == 63 && ChessSquare.parse("e4") == 28)
    #expect(ChessSquare.parse("i1") == nil && ChessSquare.parse("a9") == nil)
    #expect(ChessSquare.name(28) == "e4")
    #expect(try move("e7e8q") == ChessMove(from: 52, to: 60, promotion: .queen))
    #expect(try move("e7e8n").uci == "e7e8n")
    #expect(ChessMove(uci: "e7e8k") == nil && ChessMove(uci: "e2") == nil)
}

// MARK: Perft (https://www.chessprogramming.org/Perft_Results)

@Test(arguments: [
    (ChessPosition.startFEN, [20, 400, 8902, 197_281]),
    ("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", [48, 2039, 97_862]),   // Kiwipete
    ("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", [14, 191, 2812, 43_238]),                     // position 3
    ("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", [6, 264, 9467]),        // position 4
    ("r2q1rk1/pP1p2pp/Q4n2/bbp1p3/Np6/1B3NBn/pPPP1PPP/R3K2R b KQ - 0 1", [6, 264, 9467]),        // position 4, mirrored
    ("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", [44, 1486, 62_379]),           // position 5
])
func perft(fen: String, counts: [Int]) throws {
    let p = try position(fen)
    for (i, count) in counts.enumerated() {
        #expect(p.perft(i + 1) == count, "depth \(i + 1)")
    }
}

// MARK: Special moves

private func legal(_ fen: String) throws -> Set<String> {
    Set(try position(fen).legalMoves().map(\.uci))
}

@Test func castlesBothWaysWhenClear() throws {
    let moves = try legal("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
    #expect(moves.contains("e1g1") && moves.contains("e1c1"))
    let p = try position("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1").applying(try move("e1g1"))
    #expect(p[ChessSquare.parse("g1")!] == ChessPiece(.white, .king))
    #expect(p[ChessSquare.parse("f1")!] == ChessPiece(.white, .rook))
    #expect(p[ChessSquare.parse("h1")!] == nil)
    #expect(p.castling == [.blackKing, .blackQueen])
    let q = try position("r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1").applying(try move("e8c8"))
    #expect(q[ChessSquare.parse("d8")!] == ChessPiece(.black, .rook) && q[ChessSquare.parse("a8")!] == nil)
}

@Test func doesntCastleOutOfThroughOrIntoCheckOrWithoutRights() throws {
    // In check from the e-file rook.
    #expect(!(try legal("4r1k1/8/8/8/8/8/8/R3K2R w KQ - 0 1")).contains("e1g1"))
    // f1 attacked: no king side; b1 attacked is fine for queen side.
    let through = try legal("5rk1/8/8/8/8/8/8/R3K2R w KQ - 0 1")
    #expect(!through.contains("e1g1") && through.contains("e1c1"))
    #expect(try legal("1r4k1/8/8/8/8/8/8/R3K2R w KQ - 0 1").contains("e1c1"))
    // g1 attacked: no king side; d1 attacked: no queen side.
    #expect(!(try legal("6rk/8/8/8/8/8/8/R3K2R w KQ - 0 1")).contains("e1g1"))
    #expect(!(try legal("3r2k1/8/8/8/8/8/8/R3K2R w KQ - 0 1")).contains("e1c1"))
    // Blocked, and no rights.
    #expect(!(try legal("6k1/8/8/8/8/8/8/RN2K1NR w KQ - 0 1")).contains(where: { $0 == "e1g1" || $0 == "e1c1" }))
    #expect(!(try legal("6k1/8/8/8/8/8/8/R3K2R w - - 0 1")).contains(where: { $0 == "e1g1" || $0 == "e1c1" }))
    // Moving a rook, or having it captured, loses that side's right.
    let rookMoved = try position("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1").applying(try move("h1h8"))
    #expect(rookMoved.castling == [.whiteQueen, .blackQueen])
}

@Test func capturesEnPassant() throws {
    let fen = "rnbqkbnr/ppp1p1pp/8/3pPp2/8/8/PPPP1PPP/RNBQKBNR w KQkq f6 0 3"
    #expect(try legal(fen).contains("e5f6"))
    #expect(!(try legal(fen)).contains("e5d6"))     // only right after the double step
    let p = try position(fen).applying(try move("e5f6"))
    #expect(p[ChessSquare.parse("f6")!] == ChessPiece(.white, .pawn))
    #expect(p[ChessSquare.parse("f5")!] == nil)
    #expect(p.enPassant == nil)
    // A double step sets the square.
    #expect(try position(ChessPosition.startFEN).applying(try move("e2e4")).enPassant == ChessSquare.parse("e3"))
}

@Test func enPassantThatExposesTheKingIsIllegal() throws {
    // Both pawns leave the fifth rank, opening the rook's line to the king.
    #expect(!(try legal("8/8/8/K2pP2r/8/8/8/7k w - d6 0 1")).contains("e5d6"))
}

@Test func promotesToAnyOfFourPieces() throws {
    let moves = try legal("8/P7/8/8/8/8/8/K6k w - - 0 1")
    #expect(["a7a8q", "a7a8r", "a7a8b", "a7a8n"].allSatisfy(moves.contains))
    #expect(!moves.contains("a7a8"))
    let p = try position("8/P7/8/8/8/8/8/K6k w - - 0 1").applying(try move("a7a8n"))
    #expect(p[56] == ChessPiece(.white, .knight))
    // Capturing onto the last rank promotes too.
    #expect(try legal("1r6/P7/8/8/8/8/8/K6k w - - 0 1").contains("a7b8q"))
}

@Test func pinnedPiecesStayOnTheLine() throws {
    // The e2 knight is pinned by the e8 rook; the d2 bishop can only slide along the a5–e1 diagonal.
    let moves = try legal("4r1k1/8/8/b7/8/8/3BN3/4K3 w - - 0 1")
    #expect(!moves.contains(where: { $0.hasPrefix("e2") }))
    #expect(moves.filter { $0.hasPrefix("d2") }.sorted() == ["d2a5", "d2b4", "d2c3"])
}

@Test func onlyEvasionsInCheck() throws {
    // Black queen checks from h4 on the e1–h4 diagonal.
    let p = try position("rnb1kbnr/pppp1ppp/8/4p3/5P1q/8/PPPPP1PP/RNBQKBNR w KQkq - 1 3")
    #expect(p.isCheck)
    #expect(Set(p.legalMoves().map(\.uci)) == ["g2g3"])
}

// MARK: Mate

@Test func detectsCheckmate() throws {
    let fools = try position("rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3")
    #expect(fools.isCheckmate && !fools.isStalemate)
    let backRank = try position("6k1/5ppp/8/8/8/8/8/K2R4 w - - 0 1").applying(try move("d1d8"))
    #expect(backRank.isCheckmate)
    #expect(!(try position(ChessPosition.startFEN)).isCheckmate)
    let check = try position("6k1/5pp1/8/8/8/8/8/K2R4 w - - 0 1").applying(try move("d1d8"))
    #expect(check.isCheck && !check.isCheckmate)       // h7 is free
}

@Test func stalemateIsNotMate() throws {
    let p = try position("k7/2Q5/1K6/8/8/8/8/8 b - - 0 1")
    #expect(p.isStalemate && !p.isCheckmate && !p.isCheck)
}
