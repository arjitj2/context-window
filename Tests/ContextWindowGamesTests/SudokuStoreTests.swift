import Foundation
import Testing
@testable import ContextWindowGames

private let wiki = "53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79"
/// Graded hard (made by `SudokuGenerator.make(level: .hard, seed: 1)`).
private let hardClues = "2..5....86.1....4..9.....6.13........7...1.89...9....2.2..7...43...8.......1.269."
private let inkala = "8.........36.......7..9.2...5...7.......457.....1...3...1....68..85...1..9....4.."

private func puzzle(_ clues: String, _ level: SudokuLevel) throws -> SudokuPuzzle {
    let grid = try #require(SudokuGrid(string: clues))
    return SudokuPuzzle(clues: grid, solution: try #require(SudokuSolver.solve(grid)), level: level)
}

private func tempFile() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("sudoku.json")
}

@Test func roundTripsEverythingIncludingUndo() throws {
    let file = tempFile()
    let clues = try #require(SudokuGrid(string: wiki))
    let puzzle = SudokuPuzzle(clues: clues, solution: try #require(SudokuSolver.solve(clues)), level: .easy)
    let store = SudokuStore(file: file)
    var s = SudokuSession(); s.start(puzzle)
    _ = s.handle(.click(cell: 11), now: Date()); _ = s.handle(.mark(4), now: Date())
    _ = s.handle(.click(cell: 2), now: Date()); _ = s.handle(.digit(4), now: Date())
    store.session = s
    store.setReady(puzzle)
    store.recordSolve(SolveSummary(level: .hard, time: 600))
    store.recordSolve(SolveSummary(level: .hard, time: 500))

    let reloaded = SudokuStore(file: file)
    #expect(reloaded.session == s)
    #expect(reloaded.ready(.easy) == puzzle && reloaded.takeReady(.easy) == puzzle && reloaded.ready(.easy) == nil)
    #expect(reloaded.stats(.hard) == SudokuStats(solved: 2, best: 500))
    #expect(reloaded.totalSolved == 2)
    var again = reloaded.session
    _ = again.handle(.undo, now: Date())
    #expect(again.board?.marks(at: 11) == [4])        // undo after a restart restores the cleared mark
}

@Test func aCorruptFileIsSetAsideNotOverwritten() throws {
    let file = tempFile()
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: file)
    let store = SudokuStore(file: file)
    #expect(store.session == SudokuSession())
    let bad = file.deletingLastPathComponent().appendingPathComponent("sudoku.json.bad")
    #expect(try String(contentsOf: bad, encoding: .utf8) == "not json")
}

@Test func missingFileStartsFresh() {
    #expect(SudokuStore(file: tempFile()).totalSolved == 0)
}

@Test func aCorruptFileReplacesAnOlderBadFileAndSavingStillWorks() throws {
    let file = tempFile()
    let dir = file.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let bad = dir.appendingPathComponent("sudoku.json.bad")
    try Data("older".utf8).write(to: bad)
    try Data(#"{"unexpected": true}"#.utf8).write(to: file)   // valid JSON, wrong shape

    let store = SudokuStore(file: file)
    #expect(try String(contentsOf: bad, encoding: .utf8) == #"{"unexpected": true}"#)
    #expect(!FileManager.default.fileExists(atPath: file.path))
    store.recordSolve(SolveSummary(level: .easy, time: 42))
    #expect(SudokuStore(file: file).stats(.easy) == SudokuStats(solved: 1, best: 42))
}

@Test func takingReadyLeavesOtherLevelsAndBestKeepsTheMinimum() throws {
    let file = tempFile()
    let easy = try puzzle(wiki, .easy)
    let hard = try puzzle(hardClues, .hard)
    let store = SudokuStore(file: file)
    store.setReady(easy)
    store.setReady(hard)
    #expect(store.takeReady(.medium) == nil)
    #expect(store.takeReady(.easy) == easy)
    store.recordSolve(SolveSummary(level: .medium, time: 300))
    store.recordSolve(SolveSummary(level: .medium, time: 400))

    let reloaded = SudokuStore(file: file)
    #expect(reloaded.ready(.easy) == nil)
    #expect(reloaded.ready(.hard) == hard)
    #expect(reloaded.stats(.medium) == SudokuStats(solved: 2, best: 300))
    #expect(reloaded.stats(.easy) == SudokuStats(solved: 0, best: nil))
}

@Test func loadingDropsReadyPuzzlesThatNoLongerGradeAsTheirLevel() throws {
    let file = tempFile()
    #expect(SudokuGrader.level(of: try #require(SudokuGrid(string: hardClues))) == .hard)
    let store = SudokuStore(file: file)
    let easy = try puzzle(wiki, .easy)
    store.setReady(easy)
    store.setReady(try puzzle(inkala, .hard))     // beyond hard: made before hard had a ceiling
    store.setReady(try puzzle(wiki, .medium))     // grades easy, not medium
    var s = SudokuSession(); s.start(try puzzle(inkala, .hard))
    store.session = s

    let reloaded = SudokuStore(file: file)
    #expect(reloaded.ready(.easy) == easy)
    #expect(reloaded.ready(.medium) == nil)
    #expect(reloaded.ready(.hard) == nil)
    #expect(reloaded.session == s)                // the puzzle in progress is left alone
    #expect(SudokuStore(file: file).ready(.hard) == nil)   // and the drop is saved
}
