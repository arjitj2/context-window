import Foundation
import Testing
@testable import ContextWindowGames

/// The shipped set, read straight from the repo.
let chessSet: ChessPuzzleSet = {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Resources").appendingPathComponent(ChessPuzzleSet.fileName)
    return try! ChessPuzzleSet(contentsOf: url)
}()

private func sq(_ name: String) -> Int { ChessSquare.parse(name)! }

private func realPuzzle(_ id: String) throws -> ChessPuzzle { try #require(chessSet.puzzle(id: id)) }

/// Plays `from` → `to` the way the player would, by clicking both squares.
@discardableResult
private func clickMove(_ s: inout ChessSession, _ move: ChessMove) -> ChessSession.Outcome {
    _ = s.handle(.click(square: move.from))
    return s.handle(.click(square: move.to))
}

/// A legal move for the player that's neither the solution nor a mate.
private func wrongMove(_ board: ChessBoard) -> ChessMove? {
    board.position.legalMoves().first { $0 != board.expected && !board.position.applying($0).isCheckmate }
}

// MARK: The set

@Test func theSetLoadsAboutAThousandPerLevel() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Resources").appendingPathComponent(ChessPuzzleSet.fileName)
    let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").filter { !$0.hasPrefix("#") }
    #expect(chessSet.puzzles.count == lines.count)        // every line parses and replays
    for level in ChessLevel.allCases {
        let pool = chessSet.puzzles(level)
        #expect((900...1100).contains(pool.count), "\(level)")
        #expect(pool.allSatisfy { (2...8).contains($0.moves.count) })
    }
    #expect(chessSet.puzzles(.easy).allSatisfy { $0.rating < 1200 })
    #expect(chessSet.puzzles(.medium).allSatisfy { (1200..<1700).contains($0.rating) })
    #expect(chessSet.puzzles(.hard).allSatisfy { (1700..<2200).contains($0.rating) })
    #expect(Set(chessSet.puzzles.map(\.id)).count == chessSet.puzzles.count)
}

@Test func parsesLinesAndSkipsBadOnes() throws {
    let text = """
    # a comment
    easy,0XeMH,1R4k1/4r2p/3pN1p1/p2Pb3/8/5K1P/r4P2/8 b - - 4 36,g8f7 b8f8,1100
    easy,bad1,1R4k1/4r2p/3pN1p1/p2Pb3/8/5K1P/r4P2/8 b - - 4 36,g8f7 a2a8,1100
    easy,bad2,not a fen,g8f7 b8f8,1100
    medium,bad3,1R4k1/4r2p/3pN1p1/p2Pb3/8/5K1P/r4P2/8 b - - 4 36,g8f7,1300
    """
    let set = try ChessPuzzleSet(data: Data(text.utf8))
    #expect(set.puzzles.map(\.id) == ["0XeMH"])
    let p = try #require(set.puzzle(id: "0XeMH"))
    #expect(p.moves.map(\.uci) == ["g8f7", "b8f8"] && p.rating == 1100 && p.level == .easy)
    #expect(p.player == .white)
    #expect(throws: ChessPuzzleSet.LoadError.self) { try ChessPuzzleSet(data: Data([0xFF, 0xFE, 0xFD])) }
}

// MARK: Puzzle flow

@Test func playsTheOpponentsFirstMoveAndSolvesOnTheRightPath() throws {
    let puzzle = try realPuzzle("06fUn")      // black to play after b8b7: c1c8, c8d8, d8e8 for white
    var s = ChessSession()
    s.start(puzzle)
    let board = try #require(s.board)
    #expect(board.lastMove == puzzle.moves[0])
    #expect(board.player == .white && !board.flipped)
    #expect(board.played.count == 1)
    #expect(ChessText.status(s) == "your move: white")

    for i in stride(from: 1, to: puzzle.moves.count, by: 2) {
        let outcome = clickMove(&s, puzzle.moves[i])
        if i == puzzle.moves.count - 1 {
            #expect(outcome == .solved(ChessSolveSummary(puzzleID: "06fUn", level: .easy, firstTry: true)))
        } else {
            #expect(outcome == .changed)
            #expect(s.replyPending && s.board?.lastMove == puzzle.moves[i])   // the reply waits
            #expect(s.board?.expected == nil && s.board?.isOwnPiece(puzzle.moves[i + 2].from) == false)
            #expect(s.playReply() == true)
            #expect(!s.replyPending && s.board?.lastMove == puzzle.moves[i + 1])
        }
    }
    #expect(s.screen == .solved(ChessSolveSummary(puzzleID: "06fUn", level: .easy, firstTry: true)))
    #expect(s.board?.isSolved == true)
    #expect(ChessText.status(s) == "solved")
}

@Test func aWrongMoveIsNotItAndMissesTheFirstTry() throws {
    let puzzle = try realPuzzle("06fUn")
    var s = ChessSession()
    s.start(puzzle)
    let before = try #require(s.board)
    let wrong = try #require(wrongMove(before))
    #expect(clickMove(&s, wrong) == .changed)
    #expect(s.feedback == .notIt)
    #expect(ChessText.status(s) == "not it, try again")
    #expect(s.board?.position == before.position)
    #expect(s.board?.missed == true)
    #expect(s.board?.selected == nil)
    // Keep trying: the right line still solves, but not first try.
    var outcome = ChessSession.Outcome.none
    for i in stride(from: 1, to: puzzle.moves.count, by: 2) { outcome = clickMove(&s, puzzle.moves[i]) }
    #expect(outcome == .solved(ChessSolveSummary(puzzleID: "06fUn", level: .easy, firstTry: false)))
    #expect(ChessText.status(s) == "solved")
}

@Test func anIllegalMoveIsntMade() throws {
    var s = ChessSession()
    s.start(try realPuzzle("06fUn"))
    let before = try #require(s.board)
    // The white king on g1 can't jump to g3.
    _ = s.handle(.click(square: sq("g1")))
    #expect(s.board?.selected == sq("g1"))
    _ = s.handle(.click(square: sq("g3")))
    #expect(s.board?.position == before.position && s.board?.missed == false && s.feedback == nil)
    #expect(s.board?.selected == nil)
    // Nor can an opponent's piece be picked up.
    _ = s.handle(.click(square: sq("h8")))
    #expect(s.board?.selected == nil)
}

@Test func anAlternativeMateIsAccepted() throws {
    // Find a mate-in-one in the set with more than one mating move.
    var found: (ChessPuzzle, ChessMove)?
    for puzzle in chessSet.puzzles where puzzle.moves.count == 2 {
        let board = ChessBoard(puzzle: puzzle)
        if let alt = board.position.legalMoves().first(where: { $0 != board.expected && board.position.applying($0).isCheckmate }) {
            found = (puzzle, alt)
            break
        }
    }
    let (puzzle, alt) = try #require(found)
    var s = ChessSession()
    s.start(puzzle)
    #expect(clickMove(&s, alt) == .solved(ChessSolveSummary(puzzleID: puzzle.id, level: puzzle.level, firstTry: true)))
    #expect(s.board?.lastMove?.from == alt.from && s.board?.lastMove?.to == alt.to)
    #expect(s.board?.position.isCheckmate == true)
}

@Test func aMateOtherThanTheSolutionEndsALongerPuzzleToo() throws {
    // Synthetic: after b8a8, the solution is Re8#, but h8=Q# (a queen, since h7h8 isn't the solution's squares) also mates.
    let puzzle = try #require(ChessPuzzle(id: "t1", fen: "1k6/7P/1K6/8/8/8/8/4R3 b - - 0 1",
                                          moves: [ChessMove(uci: "b8a8")!, ChessMove(uci: "e1e8")!], rating: 900, level: .easy))
    var board = ChessBoard(puzzle: puzzle)
    #expect(board.play(from: sq("h7"), to: sq("h8")) == .solved)
    #expect(board.lastMove == ChessMove(uci: "h7h8q"))
}

@Test func promotionTakesTheSolutionsPiece() throws {
    // Synthetic under-promotion: the solution mates with a rook.
    let puzzle = try #require(ChessPuzzle(id: "t2", fen: "1k6/7P/1K6/8/8/8/8/8 b - - 0 1",
                                          moves: [ChessMove(uci: "b8a8")!, ChessMove(uci: "h7h8r")!], rating: 900, level: .easy))
    var board = ChessBoard(puzzle: puzzle)
    #expect(board.play(from: sq("h7"), to: sq("h8")) == .solved)
    #expect(board.lastMove == ChessMove(uci: "h7h8r"))
}

@Test func aRealPromotionPuzzleSolves() throws {
    let puzzle = try realPuzzle("QxldK")      // c3c4 a3a2 d1e3 a2a1q, black to play
    var s = ChessSession()
    s.start(puzzle)
    #expect(s.board?.player == .black && s.board?.flipped == true)
    #expect(ChessText.status(s) == "your move: black")
    #expect(clickMove(&s, ChessMove(uci: "a3a2")!) == .changed)
    #expect(clickMove(&s, ChessMove(from: sq("a2"), to: sq("a1"))) == .solved(ChessSolveSummary(puzzleID: "QxldK", level: .easy, firstTry: true)))
    #expect(s.board?.position[sq("a1")] == ChessPiece(.black, .queen))
}

@Test func hintNamesThePieceThenLightsItUp() throws {
    let puzzle = try realPuzzle("06fUn")
    var s = ChessSession()
    s.start(puzzle)
    #expect(s.handle(.hint) == .changed)
    let expected = puzzle.moves[1]
    let kind = try #require(s.board?.position[expected.from]?.kind)
    #expect(s.nudge == "Move your \(kind.rawValue)")
    #expect(ChessText.keyHints(s) == [KeyHint("?", "Move your \(kind.rawValue)")])
    #expect(s.highlightedSquares.isEmpty)
    _ = s.handle(.hint)
    #expect(s.highlightedSquares == [expected.from, expected.to])
    #expect(s.board?.hinted == true)
    // The right move takes the hint down; the puzzle no longer counts as first try.
    var outcome = ChessSession.Outcome.none
    outcome = clickMove(&s, expected)
    #expect(s.nudge == nil && s.highlightedSquares.isEmpty)
    for i in stride(from: 3, to: puzzle.moves.count, by: 2) { outcome = clickMove(&s, puzzle.moves[i]) }
    #expect(outcome == .solved(ChessSolveSummary(puzzleID: "06fUn", level: .easy, firstTry: false)))
}

// MARK: Input

@Test func cursorAndPickWorkInScreenDirections() throws {
    var s = ChessSession()
    s.start(try realPuzzle("06fUn"))      // white at the bottom
    #expect(s.board?.cursor == sq("g1"))  // starts on the player's king
    _ = s.handle(.move(dRow: -1, dCol: 0))
    #expect(s.board?.cursor == sq("g2"))
    _ = s.handle(.move(dRow: 0, dCol: 1))
    #expect(s.board?.cursor == sq("h2"))
    _ = s.handle(.move(dRow: 0, dCol: 1))
    #expect(s.board?.cursor == sq("h2"))  // stops at the edge
    // x on a pawn picks it up and shows where it can go; x again puts it back.
    #expect(s.handle(.pick) == .changed)
    #expect(s.board?.selected == sq("h2"))
    #expect(s.board?.targets == [sq("h3")])          // the h4 bishop blocks the double step
    _ = s.handle(.pick)
    #expect(s.board?.selected == nil)
    // x on an empty square does nothing.
    _ = s.handle(.move(dRow: -1, dCol: 0))
    #expect(s.handle(.pick) == .none)

    var black = ChessSession()
    black.start(try realPuzzle("QxldK"))   // black at the bottom: up goes toward rank 1
    let king = try #require(black.board?.cursor)
    _ = black.handle(.move(dRow: -1, dCol: 0))
    #expect(black.board?.cursor == king - 8)
    _ = black.handle(.move(dRow: 0, dCol: -1))
    #expect(black.board?.cursor == king - 7)       // left goes toward file h
}

@Test func pickAndPlaceWithTheKeyboard() throws {
    let puzzle = try realPuzzle("0XeMH")         // white mates with b8f8
    var s = ChessSession()
    s.start(puzzle)
    for _ in 0..<8 { _ = s.handle(.move(dRow: -1, dCol: 0)) }
    for _ in 0..<8 { _ = s.handle(.move(dRow: 0, dCol: -1)) }
    _ = s.handle(.move(dRow: 0, dCol: 1))
    #expect(s.board?.cursor == sq("b8"))
    _ = s.handle(.pick)
    for _ in 0..<4 { _ = s.handle(.move(dRow: 0, dCol: 1)) }
    #expect(s.handle(.pick) == .solved(ChessSolveSummary(puzzleID: "0XeMH", level: .easy, firstTry: true)))
}

@Test func screenMappingFlipsForBlack() {
    #expect(ChessBoard.square(row: 7, col: 0, flipped: false) == 0)     // a1 bottom left
    #expect(ChessBoard.square(row: 0, col: 7, flipped: false) == 63)
    #expect(ChessBoard.square(row: 7, col: 0, flipped: true) == 63)     // h8 bottom left
    #expect(ChessBoard.square(row: 0, col: 0, flipped: true) == 7)
    for square in 0..<64 {
        for flipped in [false, true] {
            let (row, col) = ChessBoard.screen(square, flipped: flipped)
            #expect(ChessBoard.square(row: row, col: col, flipped: flipped) == square)
        }
    }
}

@Test func chessKeysMapToInputs() {
    #expect(ChessKeys.input(keyCode: 123, command: false, shift: false) == .move(dRow: 0, dCol: -1))
    #expect(ChessKeys.input(keyCode: 126, command: false, shift: false) == .move(dRow: -1, dCol: 0))
    #expect(ChessKeys.input(keyCode: 7, command: false, shift: false) == .pick)
    #expect(ChessKeys.input(keyCode: 19, command: false, shift: false) == .digit(2))
    #expect(ChessKeys.input(keyCode: 85, command: false, shift: false) == .digit(3))
    #expect(ChessKeys.input(keyCode: 44, characters: "?", command: false, shift: true) == .hint)
    #expect(ChessKeys.input(keyCode: 45, command: true, shift: false) == .abandon)
    #expect(ChessKeys.input(keyCode: 6, command: true, shift: false) == nil)
    #expect(ChessKeys.input(keyCode: 0, command: false, shift: false) == nil)
}

// MARK: Screens

@Test func pickerSolvedAndAbandon() throws {
    var s = ChessSession()
    #expect(s.handle(.digit(2)) == .needPuzzle(.medium))
    #expect(s.handle(.digit(4)) == .none)
    #expect(ChessText.keyHints(s) == [KeyHint("1-3", "start a puzzle")])
    s.start(try realPuzzle("0XeMH"))
    #expect(ChessText.keyHints(s) == [KeyHint("↑↓←→", "move"), KeyHint("x", "pick/place"), KeyHint("?", "hint"), KeyHint("1-3", "level")])
    #expect(s.handle(.digit(4)) == .none && s.screen == .playing)
    // ⌘N asks, any other input cancels, ⌘N twice abandons.
    _ = s.handle(.abandon)
    #expect(s.screen == .confirmingAbandon && ChessText.status(s) == ChessText.abandonPrompt)
    _ = s.handle(.move(dRow: 0, dCol: 1))
    #expect(s.screen == .playing)
    _ = s.handle(.abandon)
    #expect(s.handle(.abandon) == .abandoned(.easy))
    #expect(s.screen == .picker && s.board == nil)
    // After a solve the board stays; x goes on to the next puzzle of the level.
    s.start(try realPuzzle("0XeMH"))
    clickMove(&s, ChessMove(uci: "b8f8")!)
    #expect(s.board != nil)
    #expect(ChessText.keyHints(s) == [KeyHint("x", "next puzzle"), KeyHint("1-3", "level")])
    #expect(s.handle(.pick) == .needPuzzle(.easy))
    #expect(s.handle(.digit(3)) == .needPuzzle(.hard))
    #expect(s.handle(.abandon) == .changed)
    #expect(s.screen == .picker)
}

@Test func digitsSwitchLevelMidPuzzle() throws {
    var s = ChessSession()
    let puzzle = try realPuzzle("06fUn")
    // Untouched: switching gives nothing up.
    s.start(puzzle)
    #expect(s.handle(.digit(3)) == .switched(gaveUp: nil, to: .hard))
    #expect(s.screen == .picker && s.board == nil)
    // A hint counts as touching it.
    s.start(puzzle)
    _ = s.handle(.hint)
    #expect(s.handle(.digit(1)) == .switched(gaveUp: puzzle.level, to: .easy))
    #expect(s.nudge == nil)
    // So does a right move.
    s.start(puzzle)
    clickMove(&s, puzzle.moves[1])
    #expect(s.handle(.digit(2)) == .switched(gaveUp: puzzle.level, to: .medium))
}

@Test func textLines() throws {
    #expect(ChessText.title == "Chess")
    #expect(ChessText.pickerRow(.easy, stats: ChessStats(), ready: true) == "1  easy     0 played")
    #expect(ChessText.pickerRow(.medium, stats: ChessStats(), ready: false) == "2  medium   loading…")
    #expect(ChessText.pickerRow(.hard, stats: ChessStats(played: 12, solvedFirstTry: 8, streak: 3, bestStreak: 5), ready: true)
        == "3  hard    12 · 8 first try · streak 3")
    #expect(ChessText.pickerRow(.hard, stats: ChessStats(played: 2, solvedFirstTry: 0), ready: true) == "3  hard     2 · 0 first try")
    var s = ChessSession()
    #expect(ChessText.headerRight(s, stats: ChessStats(), totalPlayed: 17) == ["17 played"])
    s.start(try realPuzzle("0XeMH"))
    let streak3 = ChessStats(played: 4, solvedFirstTry: 3, streak: 3, bestStreak: 3)
    #expect(ChessText.headerRight(s, stats: streak3, totalPlayed: 17)
        == ["easy · your move: white · streak 3", "easy · white · streak 3", "white · streak 3", "white"])
    #expect(ChessText.headerRight(s, stats: ChessStats(), totalPlayed: 17).first == "easy · your move: white")
    let wrong = try #require(s.board?.position.legalMoves().first { $0 != s.board?.expected && !(s.board!.position.applying($0).isCheckmate) })
    clickMove(&s, wrong)
    #expect(ChessText.headerRight(s, stats: ChessStats(), totalPlayed: 17)[0...1] == ["easy · not it, try again", "easy · not it"])
    clickMove(&s, ChessMove(uci: "b8f8")!)
    #expect(ChessText.headerRight(s, stats: streak3, totalPlayed: 17).first == "easy · solved · streak 3")
}
