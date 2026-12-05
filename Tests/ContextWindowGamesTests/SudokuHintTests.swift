import Foundation
import Testing
@testable import ContextWindowGames

// Each kind of nudge on a hand-built candidate board (one pattern, everything
// else open), then the hint on real boards and how `?` behaves in play.

private let full = Set(1...9)
private func at(_ r: Int, _ c: Int) -> Int { r * 9 + c }
private func open() -> [Set<Int>] { Array(repeating: full, count: 81) }
private func row(_ r: Int) -> Set<Int> { Set((0..<9).map { at(r, $0) }) }
private func column(_ c: Int) -> Set<Int> { Set((0..<9).map { at($0, c) }) }
private func box(_ b: Int) -> Set<Int> { Set((0..<81).filter { ($0 / 27) * 3 + ($0 % 9) / 3 == b }) }

/// The hint for the first step on a candidate board.
private func hint(_ cands: [Set<Int>]) throws -> SudokuHint {
    SudokuHint(try #require(SudokuGrader.Board(candidates: cands).firstStep()))
}

private let wiki = "53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79"
private let t0 = Date(timeIntervalSince1970: 0)

private func wikiPuzzle() throws -> SudokuPuzzle {
    let clues = try #require(SudokuGrid(string: wiki))
    return SudokuPuzzle(clues: clues, solution: try #require(SudokuSolver.solve(clues)), level: .easy)
}

private func playing() throws -> SudokuSession {
    var s = SudokuSession()
    s.start(try wikiPuzzle())
    return s
}

// MARK: Each kind of nudge

@Test func hiddenSingleNamesTheDigitAndUnitAndLightsTheCell() throws {
    var c = open()
    for col in 0..<9 where col != 5 { c[at(8, col)].remove(3) }
    let h = try hint(c)
    #expect(h.text == "Look for a 3 in row 9")
    #expect(h.cells == [at(8, 5)])
}

@Test func nakedSingleNamesTheBoxAndLightsTheCell() throws {
    var c = open()
    c[at(4, 7)] = [5]
    let h = try hint(c)
    #expect(h.text == "One cell in box 6 has only one option")
    #expect(h.cells == [at(4, 7)])
}

@Test func lockedCandidatesNameTheDigitAndLightTheUnit() throws {
    var c = open()
    for r in 1...2 { for col in 0..<3 { c[at(r, col)].remove(4) } }   // 4s in box 1 sit on row 1
    let h = try hint(c)
    #expect(h.text == "Look for locked 4s in box 1")
    #expect(h.cells == box(0))
}

@Test func nakedPairNamesTheUnitAndLightsIt() throws {
    var c = open()
    c[at(2, 3)] = [5, 8]; c[at(6, 3)] = [5, 8]
    let h = try hint(c)
    #expect(h.text == "Look for a pair in column 4")
    #expect(h.cells == column(3))
}

@Test func hiddenPairNamesTheUnitAndLightsIt() throws {
    var c = open()
    for i in box(4) where i != at(3, 3) && i != at(5, 5) { c[i].subtract([6, 7]) }
    let h = try hint(c)
    #expect(h.text == "Look for a hidden pair in box 5")
    #expect(h.cells == box(4))
}

@Test func nakedTripleNamesTheUnitAndLightsIt() throws {
    var c = open()
    c[at(0, 0)] = [1, 2]; c[at(0, 4)] = [2, 3]; c[at(0, 8)] = [1, 3]
    let h = try hint(c)
    #expect(h.text == "Look for a triple in row 1")
    #expect(h.cells == row(0))
}

@Test func hiddenTripleNamesTheUnitAndLightsIt() throws {
    var c = open()
    c[at(0, 0)] = [1, 2, 5, 6]; c[at(0, 4)] = [2, 3, 7]; c[at(0, 8)] = [1, 3, 8, 9]
    for col in [1, 2, 3, 5, 6, 7] { c[at(0, col)] = full.subtracting([1, 2, 3]) }
    let h = try hint(c)
    #expect(h.text == "Look for a hidden triple in row 1")
    #expect(h.cells == row(0))
}

@Test func xWingNamesTheDigitAndLightsItsCorners() throws {
    var c = open()
    for r in [1, 4] { for col in 0..<9 where col != 2 && col != 6 { c[at(r, col)].remove(5) } }
    let h = try hint(c)
    #expect(h.text == "Look for an X-wing on 5s")
    #expect(h.cells == [at(1, 2), at(1, 6), at(4, 2), at(4, 6)])
}

@Test func xyWingNamesThePivotsBoxAndLightsItsThreeCells() throws {
    var c = open()
    c[at(4, 4)] = [1, 2]; c[at(4, 0)] = [1, 3]; c[at(0, 4)] = [2, 3]
    let h = try hint(c)
    #expect(h.text == "Look for an XY-wing around box 5")
    #expect(h.cells == [at(4, 4), at(4, 0), at(0, 4)])
}

@Test func swordfishNamesTheDigitAndLightsItsCells() throws {
    var c = open()
    let rows: [Int: Set<Int>] = [0: [1, 4], 3: [4, 8], 7: [1, 8]]
    for (r, cols) in rows { for col in 0..<9 where !cols.contains(col) { c[at(r, col)].remove(7) } }
    let h = try hint(c)
    #expect(h.text == "Look for a swordfish on 7s")
    #expect(h.cells == [at(0, 1), at(0, 4), at(3, 4), at(3, 8), at(7, 1), at(7, 8)])
}

@Test func theSimplestStepWins() throws {
    var c = open()
    for r in [1, 4] { for col in 0..<9 where col != 2 && col != 6 { c[at(r, col)].remove(5) } }   // an X-wing…
    c[at(2, 3)] = [5, 8]; c[at(6, 3)] = [5, 8]                                                     // …and a pair
    #expect(try hint(c).text == "Look for a pair in column 4")
    c[at(8, 8)] = [9]                                                                              // …and a single
    #expect(try hint(c).text == "One cell in box 9 has only one option")
}

// MARK: Real boards

@Test func aRealBoardGetsASingleOnAnEmptyCell() throws {
    let board = SudokuBoard(puzzle: try wikiPuzzle())
    let h = SudokuHint.next(for: board)
    #expect(h.text.hasPrefix("Look for a ") || h.text.hasPrefix("One cell in box "))
    let cell = try #require(h.cells.first)
    #expect(h.cells.count == 1 && board.value(at: cell) == 0)
}

@Test func pencilMarksDontChangeTheHint() throws {
    var board = SudokuBoard(puzzle: try wikiPuzzle())
    let before = SudokuHint.next(for: board)
    for i in 0..<81 where board.value(at: i) == 0 { board.cursor = i; board.toggleMark(1) }
    #expect(SudokuHint.next(for: board) == before)
}

@Test func aWrongEntrySaysSoWithoutSayingWhich() throws {
    let puzzle = try wikiPuzzle()
    var board = SudokuBoard(puzzle: puzzle)
    board.cursor = 2                                   // r1c3 is empty
    board.place(puzzle.solution[2] == 1 ? 2 : 1)       // not the answer
    #expect(SudokuHint.next(for: board) == .wrongEntry)
    #expect(SudokuHint.wrongEntry.text == "One of your numbers is wrong")
    #expect(SudokuHint.wrongEntry.cells.isEmpty)
}

@Test func correctEntriesAreUsedForTheNextStep() throws {
    let puzzle = try wikiPuzzle()
    var board = SudokuBoard(puzzle: puzzle)
    let first = SudokuHint.next(for: board)
    let cell = try #require(first.cells.first)
    board.cursor = cell
    board.place(puzzle.solution[cell])
    let next = SudokuHint.next(for: board)
    #expect(next != .wrongEntry)
    #expect(!next.cells.contains(cell))
}

@Test func nothingToDeduceStaysSensible() {
    // No clues at all: no technique applies.
    let empty = SudokuGrid(cells: Array(repeating: 0, count: 81))
    #expect(SudokuGrader.firstStep(empty) == nil)
    let solution = SudokuSolver.solve(empty)!
    let board = SudokuBoard(puzzle: SudokuPuzzle(clues: empty, solution: solution, level: .hard))
    #expect(SudokuHint.next(for: board) == .noStep)
    #expect(SudokuHint.noStep.text == "No simple step from here")
}

// MARK: Keys and play

@Test func questionMarkMatchesTheTypedCharacter() {
    #expect(SudokuKeys.input(keyCode: 44, characters: "?", command: false, shift: true) == .hint)   // US ⇧/
    #expect(SudokuKeys.input(keyCode: 27, characters: "?", command: false, shift: true) == .hint)   // German ⇧ß
    #expect(SudokuKeys.input(keyCode: 44, characters: "/", command: false, shift: false) == nil)
    #expect(SudokuKeys.input(keyCode: 21, characters: "$", command: false, shift: true) == .mark(4))
}

@Test func questionMarkShowsTheNudgeThenTheHighlight() throws {
    var s = try playing()
    #expect(s.nudge == nil && s.highlightedCells.isEmpty)
    #expect(s.handle(.hint, now: t0) == .none)              // the board doesn't change
    let hint = try #require(s.hint)
    #expect(s.nudge == hint.text)
    #expect(SudokuText.keyHints(s) == [KeyHint("?", hint.text)])
    #expect(s.highlightedCells.isEmpty)
    _ = s.handle(.hint, now: t0)
    #expect(s.highlightedCells == hint.cells && !hint.cells.isEmpty)
    _ = s.handle(.hint, now: t0)                            // a third ? changes nothing
    #expect(s.hint == hint && s.highlightedCells == hint.cells)
}

@Test func movingKeepsTheNudgeAndChangingTheBoardClearsIt() throws {
    var s = try playing()
    _ = s.handle(.hint, now: t0); _ = s.handle(.hint, now: t0)
    _ = s.handle(.move(dRow: 0, dCol: 1), now: t0)
    _ = s.handle(.click(cell: 40), now: t0)
    #expect(s.nudge != nil && !s.highlightedCells.isEmpty)

    _ = s.handle(.click(cell: 0), now: t0)                  // a clue: the digit does nothing
    _ = s.handle(.digit(1), now: t0)
    #expect(s.nudge != nil)

    for change: SudokuInput in [.digit(4), .mark(4), .clear, .undo, .redo] {
        _ = s.handle(.click(cell: 2), now: t0)
        _ = s.handle(.hint, now: t0); _ = s.handle(.hint, now: t0)
        _ = s.handle(change, now: t0)
        #expect(s.nudge == nil, "\(change)")
        #expect(s.highlightedCells.isEmpty, "\(change)")
        if change == .digit(4) { _ = s.handle(.clear, now: t0) }   // empty again, so the note goes on
    }
}

@Test func theNudgeHidesDuringTheAbandonConfirmAndGoesWithThePuzzle() throws {
    var s = try playing()
    _ = s.handle(.hint, now: t0)
    _ = s.handle(.abandon, now: t0)
    #expect(s.nudge == nil)
    _ = s.handle(.abandon, now: t0)
    s.start(try wikiPuzzle())
    #expect(s.hint == nil)
}

@Test func hintsArentSavedAndChangeNoTimesOrStats() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("sudoku.json")
    let game = SudokuGame(store: SudokuStore(file: file)) { _ in }
    for level in SudokuLevel.allCases { game.puzzleMade(try wikiPuzzle(), for: level, now: t0) }
    game.click(level: .easy, now: t0)
    game.tick(1, now: t0)
    game.save(now: t0)
    let elapsed = game.session.board?.elapsed
    let saved = try Data(contentsOf: file)

    #expect(game.key(keyCode: 44, characters: "?", command: false, shift: true, now: t0))
    #expect(game.key(keyCode: 44, characters: "?", command: false, shift: true, now: t0))
    #expect(game.session.nudge != nil)
    #expect(game.session.board?.elapsed == elapsed)
    #expect(try Data(contentsOf: file) == saved)               // nothing written

    game.save(now: t0)
    let reloaded = SudokuStore(file: file)
    #expect(reloaded.session.hint == nil)
    #expect(reloaded.session.board?.elapsed == elapsed)
    for level in SudokuLevel.allCases { #expect(reloaded.stats(level) == SudokuStats(solved: 0, best: nil)) }
}
