import Foundation
import Testing
@testable import ContextWindowGames

private let t0 = Date(timeIntervalSince1970: 1_000_000)

/// 4×3, mines at 3 and 8:
///
///     0 0 1 *
///     1 1 1 1
///     * 1 0 0
///
/// Opening 0 spreads to {0,1,2,4,5,6}; opening 11 then clears the rest.
private let field = MinesweeperField(cols: 4, rows: 3, mines: [3, 8])
private let puzzle = MinesweeperPuzzle(level: .medium, field: field, start: 0)

private func playing() -> MinesweeperSession {
    var s = MinesweeperSession()
    s.start(puzzle)
    return s
}

@Test func theCursorStartsOnTheStartCellAndStopsAtEdges() {
    var s = playing()
    #expect(s.board?.cursor == 0 && s.board?.showsStart == true)
    _ = s.handle(.move(dRow: -1, dCol: 0), now: t0)
    _ = s.handle(.move(dRow: 0, dCol: -1), now: t0)
    #expect(s.board?.cursor == 0)
    _ = s.handle(.move(dRow: 2, dCol: 0), now: t0)
    _ = s.handle(.move(dRow: 0, dCol: 9), now: t0)
    #expect(s.board?.cursor == 11)
}

@Test func openingAZeroSpreadsAndHidesTheStartMark() {
    var s = playing()
    let o1 = s.handle(.open, now: t0)
    #expect(o1 == .changed)
    #expect(s.board?.opened == [0, 1, 2, 4, 5, 6])
    #expect(s.board?.showsStart == false)
    let o2 = s.handle(.open, now: t0)
    #expect(o2 == .none)            // an open zero: nothing to chord
}

@Test func openingANumberOpensOnlyThatCell() {
    var s = playing()
    let o3 = s.handle(.click(cell: 9), now: t0)
    #expect(o3 == .changed)
    #expect(s.board?.opened == [9] && s.board?.cursor == 9)
}

@Test func flagsToggleOnClosedCellsAndBlockOpening() {
    var s = playing()
    _ = s.handle(.flagCell(3), now: t0)
    #expect(s.board?.flags == [3] && s.board?.minesLeft == 1 && s.board?.cursor == 3)
    let o4 = s.handle(.open, now: t0)
    #expect(o4 == .none)            // a flagged cell doesn't open
    _ = s.handle(.flag, now: t0)
    #expect(s.board?.flags == [] && s.board?.minesLeft == 2)
    _ = s.handle(.click(cell: 0), now: t0)
    let o5 = s.handle(.flag, now: t0)
    #expect(o5 == .none)            // an open cell can't be flagged
    _ = s.handle(.flagCell(7), now: t0); _ = s.handle(.flagCell(10), now: t0); _ = s.handle(.flagCell(11), now: t0)
    #expect(s.board?.minesLeft == -1)                      // more flags than mines goes negative
}

@Test func aChordWithMatchingFlagsOpensTheRest() {
    var s = playing()
    _ = s.handle(.open, now: t0)
    _ = s.handle(.flagCell(3), now: t0)
    let o6 = s.handle(.click(cell: 2), now: t0)
    #expect(o6 == .changed)   // the 1 at cell 2 has its flag: 7 opens
    #expect(s.board?.isOpen(7) == true)
    let o7 = s.handle(.click(cell: 6), now: t0)                // the 1 at cell 6 sees the flag on 3 too: 9, 10, 11 open
    #expect(o7 == .won(MinesweeperWin(level: .medium, time: 0)))
}

@Test func aChordWithTooFewFlagsDoesNothing() {
    var s = playing()
    _ = s.handle(.open, now: t0)
    _ = s.handle(.move(dRow: 0, dCol: 2), now: t0)             // onto the 1 at cell 2, which has no flag
    let before = s
    let o8 = s.handle(.open, now: t0)
    #expect(o8 == .none)
    #expect(s == before)
}

@Test func aChordWithAWrongFlagHitsAMine() {
    var s = playing()
    _ = s.handle(.open, now: t0)
    _ = s.handle(.flagCell(7), now: t0)                        // wrong: 3 is the mine
    let o9 = s.handle(.click(cell: 2), now: t0)
    #expect(o9 == .lost(.medium))
    #expect(s.screen == .lost && s.board?.exploded == 3)
}

@Test func clearingEverySafeCellWins() {
    var s = playing()
    _ = s.handle(.open, now: t0)
    s.tick(0.5, now: t0)
    let outcome = s.handle(.click(cell: 11), now: t0)
    #expect(outcome == .won(MinesweeperWin(level: .medium, time: 0.5)))
    #expect(s.board == nil && s.screen == .picker(justWon: MinesweeperWin(level: .medium, time: 0.5)))
}

@Test func openingAMineLosesAndTheNextKeyGoesToThePicker() {
    var s = playing()
    let o10 = s.handle(.click(cell: 8), now: t0)
    #expect(o10 == .lost(.medium))
    #expect(s.screen == .lost && s.board?.exploded == 8)
    let o11 = s.handle(.move(dRow: 0, dCol: 1), now: t0)
    #expect(o11 == .changed)
    #expect(s.screen == .picker(justWon: nil) && s.board == nil)
}

@Test func aDigitAfterALossStartsThatLevel() {
    var s = playing()
    _ = s.handle(.click(cell: 8), now: t0)
    let o12 = s.handle(.digit(3), now: t0)
    #expect(o12 == .needBoard(.hard))
    #expect(s.board == nil)
}

@Test func abandonNeedsConfirmingAndAnyOtherKeyCancels() {
    var s = playing()
    _ = s.handle(.open, now: t0)
    let o13 = s.handle(.abandon, now: t0)
    #expect(o13 == .changed && s.screen == .confirmingAbandon)
    let o14 = s.handle(.flag, now: t0)
    #expect(o14 == .changed && s.screen == .playing)
    #expect(s.board?.flags == [])                              // the cancelling key does nothing else
    _ = s.handle(.abandon, now: t0)
    #expect(s.cancelAbandon() && s.screen == .playing)
    _ = s.handle(.abandon, now: t0)
    let o15 = s.handle(.abandon, now: t0)
    #expect(o15 == .abandoned)
    #expect(s.board == nil && s.screen == .picker(justWon: nil))
}

@Test func thePickerStartsLevelsOneToThree() {
    var s = MinesweeperSession()
    let o16 = s.handle(.digit(1), now: t0)
    #expect(o16 == .needBoard(.easy))
    let o17 = s.handle(.digit(2), now: t0)
    #expect(o17 == .needBoard(.medium))
    let o18 = s.handle(.digit(4), now: t0)
    #expect(o18 == .none)
    let o19 = s.handle(.open, now: t0)
    #expect(o19 == .none)
}

@Test func timeCountsOnlyWhilePlayingAndNotIdle() {
    var s = MinesweeperSession()
    s.noteActivity(now: t0)
    s.tick(1, now: t0)                                         // picker: no board
    s.start(puzzle)
    s.tick(1, now: t0)                                         // no input yet since start? lastInput is t0
    #expect(s.board?.elapsed == 1)
    s.tick(1, now: t0.addingTimeInterval(61))                  // idle past the cutoff
    #expect(s.board?.elapsed == 1)
    _ = s.handle(.abandon, now: t0)
    s.tick(1, now: t0)                                         // confirming
    #expect(s.board?.elapsed == 1)
    s.cancelAbandon()
    _ = s.handle(.click(cell: 8), now: t0)
    s.tick(1, now: t0)                                         // lost
    #expect(s.board?.elapsed == 1)
}
