import Foundation
import Testing
@testable import ContextWindowGames

private func tempFile() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("chess.json")
}

@Test func storeRoundTripsThePuzzleInProgressAndStats() throws {
    let file = tempFile()
    let puzzle = try #require(chessSet.puzzle(id: "06fUn"))
    let store = ChessStore(file: file)
    var s = ChessSession()
    s.start(puzzle)
    _ = s.handle(.click(square: puzzle.moves[1].from)); _ = s.handle(.click(square: puzzle.moves[1].to))
    s.playReply()
    let wrong = try #require(s.board?.position.legalMoves().first { $0 != s.board?.expected && !(s.board!.position.applying($0).isCheckmate) })
    _ = s.handle(.click(square: wrong.from)); _ = s.handle(.click(square: wrong.to))
    store.session = s
    store.recordStart(puzzle)
    store.recordSolve(ChessSolveSummary(puzzleID: "a", level: .hard, firstTry: true))
    store.recordSolve(ChessSolveSummary(puzzleID: "b", level: .hard, firstTry: true))
    store.recordSolve(ChessSolveSummary(puzzleID: "c", level: .hard, firstTry: false))
    store.recordSolve(ChessSolveSummary(puzzleID: "d", level: .hard, firstTry: true))

    let reloaded = ChessStore(file: file)
    #expect(reloaded.session == s)
    #expect(reloaded.session.board?.played.count == 3)
    #expect(reloaded.session.board?.missed == true)
    #expect(reloaded.session.board?.position == s.board?.position)
    #expect(reloaded.stats(.hard) == ChessStats(played: 0, solvedFirstTry: 3, streak: 1, bestStreak: 2))
    #expect(reloaded.stats(.easy).played == 1)
    #expect(reloaded.playedIDs(.easy) == ["06fUn"])
    reloaded.recordAbandon(.hard)
    #expect(ChessStore(file: file).stats(.hard).streak == 0)
}

@Test func aCorruptFileIsSetAside() throws {
    let file = tempFile()
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("{ not json".utf8).write(to: file)
    let store = ChessStore(file: file)
    #expect(store.session == ChessSession())
    #expect(store.stats(.easy) == ChessStats())
    let bad = file.deletingLastPathComponent().appendingPathComponent("chess.json.bad")
    #expect(try String(contentsOf: bad, encoding: .utf8) == "{ not json")
    #expect(!FileManager.default.fileExists(atPath: file.path))
}

@Test func movesThatDontReplayAreCorrupt() throws {
    let file = tempFile()
    let puzzle = try #require(chessSet.puzzle(id: "06fUn"))
    let store = ChessStore(file: file)
    var s = ChessSession()
    s.start(puzzle)
    store.session = s
    // A player move that isn't legal in the stored position.
    var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    var session = try #require(json["session"] as? [String: Any])
    var board = try #require(session["board"] as? [String: Any])
    board["played"] = [puzzle.moves[0].uci, "a1a2"]
    session["board"] = board
    json["session"] = session
    try JSONSerialization.data(withJSONObject: json).write(to: file)
    #expect(ChessStore(file: file).session == ChessSession())
    #expect(FileManager.default.fileExists(atPath: file.path + ".bad"))
}

private let now = Date(timeIntervalSince1970: 1_000_000)

private func twoPuzzles() throws -> [ChessPuzzle] {
    let a = try #require(ChessPuzzle(id: "a", fen: "1k6/7P/1K6/8/8/8/8/8 b - - 0 1",
                                     moves: [ChessMove(uci: "b8a8")!, ChessMove(uci: "h7h8q")!], rating: 900, level: .easy))
    let b = try #require(ChessPuzzle(id: "b", fen: "1k6/7P/1K6/8/8/8/8/4R3 b - - 0 1",
                                     moves: [ChessMove(uci: "b8a8")!, ChessMove(uci: "e1e8")!], rating: 900, level: .easy))
    return [a, b]
}

@Test func gameDrawsUnplayedPuzzlesUntilThePoolRunsOut() throws {
    let game = ChessGame(store: ChessStore(file: tempFile()), puzzles: ChessPuzzleSet(puzzles: try twoPuzzles()), choose: { $0.first })
    #expect(game.key(keyCode: 18, command: false, shift: false, now: now))       // 1: easy
    #expect(game.session.board?.puzzle.id == "a")
    game.click(square: ChessSquare.parse("h7")!, now: now)
    game.click(square: ChessSquare.parse("h8")!, now: now)
    #expect(game.store.stats(.easy) == ChessStats(played: 1, solvedFirstTry: 1, streak: 1, bestStreak: 1))
    game.handle(.pick, now: now)                                                   // next puzzle
    #expect(game.session.board?.puzzle.id == "b")
    #expect(game.store.playedIDs(.easy) == ["a", "b"])
    // Abandon: streak ends. Then the pool has run out and starts over.
    game.handle(.abandon, now: now); game.handle(.abandon, now: now)
    #expect(game.store.stats(.easy).streak == 0 && game.store.stats(.easy).bestStreak == 1)
    game.click(level: .easy, now: now)
    #expect(game.session.board?.puzzle.id == "a")
    #expect(game.store.playedIDs(.easy) == ["a"])
    #expect(game.store.stats(.easy).played == 3)
    // Medium has no puzzles in this set: nothing starts.
    game.handle(.abandon, now: now); game.handle(.abandon, now: now)
    #expect(game.handle(.digit(2), now: now) == .none && game.session.screen == .picker)
    // The game restores what it saved, without a pending confirm.
    game.click(level: .easy, now: now)
    game.handle(.abandon, now: now)
    let again = ChessGame(store: ChessStore(file: game.store.file), puzzles: game.puzzles)
    #expect(again.session.screen == .playing)
}

@Test func switchingLevelMidPuzzleStartsThatLevel() throws {
    let easy = try twoPuzzles()
    let hard = try #require(ChessPuzzle(id: "h", fen: easy[0].fen, moves: easy[0].moves, rating: 1900, level: .hard))
    let game = ChessGame(store: ChessStore(file: tempFile()), puzzles: ChessPuzzleSet(puzzles: easy + [hard]), choose: { $0.first })
    game.click(level: .easy, now: now)
    game.click(square: easy[0].moves[1].from, now: now)
    game.click(square: easy[0].moves[1].to, now: now)           // solved: streak 1
    game.handle(.pick, now: now)                                // puzzle b, untouched
    #expect(game.session.board?.puzzle.id == "b")
    game.handle(.digit(3), now: now)
    #expect(game.session.board?.puzzle.id == "h" && game.session.screen == .playing)
    #expect(game.store.stats(.easy).streak == 1)                // untouched: streak kept
    game.handle(.hint, now: now)
    game.handle(.digit(1), now: now)                            // touched: hard's streak ends
    #expect(game.session.board?.puzzle.level == .easy)
    #expect(game.store.stats(.hard) == ChessStats(played: 1, solvedFirstTry: 0, streak: 0, bestStreak: 0))
}

@Test func aLevelPickedWhileLoadingStartsWhenTheSetArrives() throws {
    let game = ChessGame(store: ChessStore(file: tempFile()), choose: { $0.first })
    #expect(!game.isReady(.easy))
    #expect(game.nextPuzzle(.easy) == nil)
    game.click(level: .easy, now: now)
    #expect(game.session.screen == .picker)
    game.puzzlesLoaded(ChessPuzzleSet(puzzles: try twoPuzzles()))
    #expect(game.isReady(.easy))
    #expect(game.session.board?.puzzle.id == "a")
    #expect(game.store.stats(.easy).played == 1)
}

@Test func theOpponentsReplyPlaysAfterAShortPause() throws {
    let puzzle = try #require(chessSet.puzzle(id: "06fUn"))
    let file = tempFile()
    let game = ChessGame(store: ChessStore(file: file), puzzles: ChessPuzzleSet(puzzles: [puzzle]))
    game.click(level: .easy, now: now)
    let right = puzzle.moves[1]
    game.click(square: right.from, now: now)
    game.click(square: right.to, now: now)
    #expect(game.session.replyPending)
    game.tick(0.1, now: now.addingTimeInterval(0.1))
    #expect(game.session.board?.lastMove == right)               // still showing the player's move
    // Saved while pending: a restart plays the reply on its first tick.
    let restored = ChessGame(store: ChessStore(file: file), puzzles: ChessPuzzleSet(puzzles: [puzzle]))
    #expect(restored.session.replyPending)
    restored.tick(0.016, now: now)
    #expect(!restored.session.replyPending && restored.session.board?.lastMove == puzzle.moves[2])
    game.tick(0.2, now: now.addingTimeInterval(ChessGame.replyDelay))
    #expect(!game.session.replyPending && game.session.board?.lastMove == puzzle.moves[2])
    #expect(ChessStore(file: file).session.board?.played.count == 3)
    // Acting before the pause is over plays the reply first, then the move.
    let next = puzzle.moves[3]
    game.click(square: next.from, now: now)
    game.click(square: next.to, now: now)
    #expect(game.session.replyPending)
    game.click(square: puzzle.moves[5].from, now: now)
    #expect(!game.session.replyPending && game.session.board?.selected == puzzle.moves[5].from)
}

@Test func chessIsABoardGame() {
    let game: any BoardGame = ChessGame(store: ChessStore(file: tempFile()))
    #expect(type(of: game).title == "Chess")
    #expect(game.usesCommandKey(keyCode: 45, shift: false))
    #expect(!game.usesCommandKey(keyCode: 6, shift: false))
    #expect(game.keyHints == [KeyHint("1-3", "start a puzzle")])
}
