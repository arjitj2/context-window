import Foundation
import Testing
@testable import ContextWindowGames

private let wiki = "53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79"

private func session() throws -> SudokuSession {
    let clues = try #require(SudokuGrid(string: wiki))
    var s = SudokuSession()
    s.start(SudokuPuzzle(clues: clues, solution: try #require(SudokuSolver.solve(clues)), level: .easy))
    return s
}
private let t0 = Date(timeIntervalSince1970: 0)

@Test func keysMapByKeyCode() {
    #expect(SudokuKeys.input(keyCode: 21, command: false, shift: false) == .digit(4))
    #expect(SudokuKeys.input(keyCode: 21, command: false, shift: true) == .mark(4))
    #expect(SudokuKeys.input(keyCode: 86, command: false, shift: false) == .digit(4))   // keypad
    #expect(SudokuKeys.input(keyCode: 29, command: false, shift: false) == .clear)
    #expect(SudokuKeys.input(keyCode: 51, command: false, shift: false) == .clear)
    #expect(SudokuKeys.input(keyCode: 6, command: true, shift: false) == .undo)
    #expect(SudokuKeys.input(keyCode: 6, command: true, shift: true) == .redo)
    #expect(SudokuKeys.input(keyCode: 45, command: true, shift: false) == .abandon)
    #expect(SudokuKeys.input(keyCode: 126, command: false, shift: false) == .move(dRow: -1, dCol: 0))
    #expect(SudokuKeys.input(keyCode: 45, command: false, shift: false) == nil)   // plain N
}

@Test func placingClearsPeerMarksAndUndoRestoresThem() throws {
    var b = try #require(try session().board)
    b.cursor = 2; b.toggleMark(4)            // r0c2 is empty
    b.cursor = 11; b.toggleMark(4)           // r1c2, same column and box
    b.cursor = 2; b.place(4)
    #expect(b.value(at: 2) == 4 && b.marks(at: 2).isEmpty && b.marks(at: 11).isEmpty)
    let undid = b.undo()
    #expect(undid)
    #expect(b.value(at: 2) == 0 && b.marks(at: 2) == [4] && b.marks(at: 11) == [4])
    let redid = b.redo()
    #expect(redid && b.value(at: 2) == 4)
}

@Test func cluesAndFilledCellsIgnoreWhatTheyShould() throws {
    var b = try #require(try session().board)
    b.cursor = 0; b.place(9); b.toggleMark(9)
    #expect(b.value(at: 0) == 5 && b.marks(at: 0).isEmpty)             // clue unchanged
    b.cursor = 2; b.place(4); b.toggleMark(7)
    #expect(b.marks(at: 2).isEmpty)                                    // no marks on a filled cell
    b.place(4)
    #expect(b.value(at: 2) == 0)                                       // same digit again clears
}

@Test func clashesShowRuleBreaksNotWrongAnswers() throws {
    var b = try #require(try session().board)
    b.cursor = 2; b.place(5)                 // row 0 already has a clue 5
    #expect(b.clashes == [2])
    b.place(1)                               // wrong (answer is 4) but breaks no rule
    #expect(b.clashes.isEmpty)
}

@Test func cursorStopsAtTheEdges() throws {
    var b = try #require(try session().board)
    b.moveCursor(dRow: -1, dCol: -1)
    #expect(b.cursor == 0)
}

@Test func undoKeepsAtMost200Steps() throws {
    var b = try #require(try session().board)
    b.cursor = 2
    for i in 0..<250 { b.place(i % 2 == 0 ? 1 : 2) }
    var undone = 0
    while b.undo() { undone += 1 }
    #expect(undone == 200)
}

@Test func abandonNeedsASecondCommandN() throws {
    var s = try session()
    _ = s.handle(.click(cell: 2), now: t0)                              // an empty cell
    #expect(s.handle(.abandon, now: t0) == .changed)
    #expect(s.screen == .confirmingAbandon)
    #expect(s.handle(.digit(4), now: t0) == .changed)                  // cancels, doesn't place
    #expect(s.screen == .playing && s.board?.value(at: 2) == 0)
    _ = s.handle(.abandon, now: t0)
    #expect(s.handle(.abandon, now: t0) == .abandoned)
    #expect(s.board == nil && s.screen == .picker(justSolved: nil))
}

@Test func pickerAsksForALevel() {
    var s = SudokuSession()
    #expect(s.handle(.digit(2), now: t0) == .needPuzzle(.medium))
    #expect(s.handle(.digit(7), now: t0) == .none)
}

@Test func solvingReturnsToThePickerWithASummary() throws {
    var s = try session()
    let startBoard = try #require(s.board)
    let solution = startBoard.puzzle.solution
    _ = s.handle(.move(dRow: 0, dCol: 0), now: t0)
    s.tick(90, now: t0)
    var last = SudokuSession.Outcome.none
    for i in 0..<81 where !startBoard.isClue(i) {
        _ = s.handle(.click(cell: i), now: t0)
        last = s.handle(.digit(solution[i]), now: t0)
    }
    #expect(last == .solved(SolveSummary(level: .easy, time: 90)))
    #expect(s.screen == .picker(justSolved: SolveSummary(level: .easy, time: 90)))
}

@Test func timerStopsAfterAMinuteIdle() throws {
    var s = try session()
    _ = s.handle(.move(dRow: 0, dCol: 1), now: t0)
    s.tick(5, now: t0.addingTimeInterval(30))
    s.tick(5, now: t0.addingTimeInterval(61))
    #expect(s.board?.elapsed == 5)
}

// MARK: Beyond the plan

@Test func moreKeysMap() {
    #expect(SudokuKeys.input(keyCode: 82, command: false, shift: false) == .clear)    // keypad 0
    #expect(SudokuKeys.input(keyCode: 117, command: false, shift: false) == .clear)   // forward delete
    #expect(SudokuKeys.input(keyCode: 25, command: false, shift: false) == .digit(9))
    #expect(SudokuKeys.input(keyCode: 92, command: false, shift: true) == .mark(9))
    #expect(SudokuKeys.input(keyCode: 123, command: false, shift: false) == .move(dRow: 0, dCol: -1))
    #expect(SudokuKeys.input(keyCode: 124, command: false, shift: false) == .move(dRow: 0, dCol: 1))
    #expect(SudokuKeys.input(keyCode: 125, command: false, shift: false) == .move(dRow: 1, dCol: 0))
    #expect(SudokuKeys.input(keyCode: 21, command: true, shift: false) == nil)        // ⌘4
}

@Test func clearRemovesEntryThenMarks() throws {
    var b = try #require(try session().board)
    b.cursor = 2; b.toggleMark(3); b.toggleMark(6)
    b.clear()
    #expect(b.marks(at: 2).isEmpty)
    b.place(4); b.clear()
    #expect(b.value(at: 2) == 0)
    let undid = b.undo()
    #expect(undid && b.value(at: 2) == 4)
}

@Test func aNewMoveClearsRedo() throws {
    var b = try #require(try session().board)
    b.cursor = 2; b.place(4)
    b.undo()
    b.place(1)
    let redid = b.redo()
    #expect(!redid)
    #expect(b.value(at: 2) == 1)
}

@Test func noOpsAreNotUndoSteps() throws {
    var b = try #require(try session().board)
    b.cursor = 0; b.place(9); b.clear()      // clue
    b.cursor = 2; b.clear()                  // nothing to clear
    let undid = b.undo()
    #expect(!undid)
}

@Test func emptyCountTracksEntries() throws {
    var b = try #require(try session().board)
    let start = b.emptyCount
    #expect(start == 51)
    b.cursor = 2; b.place(4)
    #expect(b.emptyCount == start - 1)
}

@Test func savedSessionReloadsEqualAndIgnoresLastInput() throws {
    var s = try session()
    _ = s.handle(.click(cell: 2), now: t0)
    _ = s.handle(.digit(4), now: t0)
    s.tick(12, now: t0)
    let data = try JSONEncoder().encode(s)
    #expect(!String(decoding: data, as: UTF8.self).contains("lastInput"))
    var loaded = try JSONDecoder().decode(SudokuSession.self, from: data)
    #expect(loaded == s)
    var reloadedBoard = try #require(loaded.board)
    let undid = reloadedBoard.undo()
    #expect(undid && reloadedBoard.value(at: 2) == 0)
    // No input since loading: the timer waits for one.
    loaded.tick(5, now: t0)
    #expect(loaded.board?.elapsed == 12)
}

@Test func timerIgnoresThePickerAndTheConfirm() throws {
    var s = try session()
    _ = s.handle(.abandon, now: t0)
    s.tick(5, now: t0)
    #expect(s.board?.elapsed == 0)
}

@Test func inputsOnThePickerDoNothingElse() {
    var s = SudokuSession()
    #expect(s.handle(.move(dRow: 1, dCol: 0), now: t0) == .none)
    #expect(s.handle(.abandon, now: t0) == .none)
    #expect(s.screen == .picker(justSolved: nil) && s.board == nil)
}
