import Foundation
import Testing
@testable import ContextWindowGames

private let t0 = Date(timeIntervalSince1970: 1_000_000)

private func tempFile() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("minesweeper.json")
}

/// The 4×3 board from the play tests: opening 0 then 11 clears it; 8 is a mine.
private func puzzle(_ level: MinesweeperLevel) -> MinesweeperPuzzle {
    MinesweeperPuzzle(level: level, field: MinesweeperField(cols: 4, rows: 3, mines: [3, 8]), start: 0)
}

private final class Harness {
    let file = tempFile()
    var requests: [MinesweeperLevel] = []
    lazy var game = MinesweeperGame(store: MinesweeperStore(file: file)) { [unowned self] in self.requests.append($0) }

    func readyAll() {
        for level in MinesweeperLevel.allCases { game.boardMade(puzzle(level), for: level, now: t0) }
    }

    var saved: MinesweeperSession { MinesweeperStore(file: file).session }
}

// MARK: Keys

@Test func keysMapToInputs() {
    #expect(MinesweeperKeys.input(keyCode: 7, command: false, shift: false) == .open)          // x
    #expect(MinesweeperKeys.input(keyCode: 6, command: false, shift: false) == .flag)          // z
    #expect(MinesweeperKeys.input(keyCode: 123, command: false, shift: false) == .move(dRow: 0, dCol: -1))
    #expect(MinesweeperKeys.input(keyCode: 126, command: false, shift: false) == .move(dRow: -1, dCol: 0))
    #expect(MinesweeperKeys.input(keyCode: 20, command: false, shift: false) == .digit(3))
    #expect(MinesweeperKeys.input(keyCode: 83, command: false, shift: false) == .digit(1))    // keypad
    #expect(MinesweeperKeys.input(keyCode: 45, command: true, shift: false) == .abandon)       // ⌘N
    #expect(MinesweeperKeys.input(keyCode: 6, command: true, shift: false) == nil)            // ⌘Z isn't Minesweeper's
    // Panel keys never reach the board: Space, Tab, [ ], ↩, Esc.
    for code: UInt16 in [49, 48, 33, 30, 36, 53] {
        #expect(MinesweeperKeys.input(keyCode: code, command: false, shift: false) == nil)
    }
}

// MARK: Boards

@Test func minesweeperAsksForEveryMissingLevelOnce() {
    let h = Harness()
    _ = h.game
    #expect(h.requests == [.easy, .medium, .hard])
    h.game.click(level: .medium, now: t0)                          // still making: asks nothing new
    #expect(h.requests.count == 3)
    h.game.boardMade(nil, for: .hard, now: t0)
    #expect(h.requests.last == .hard && h.requests.count == 4)
    h.game.boardMade(puzzle(.medium), for: .medium, now: t0)        // the pending pick starts at once
    #expect(h.game.session.screen == .playing && h.game.session.board?.puzzle.level == .medium)
    #expect(h.requests.last == .medium && h.requests.count == 5)
    #expect(h.saved == h.game.session)
}

@Test func startingALevelUsesItsReadyBoardAndAsksForTheNext() {
    let h = Harness()
    h.readyAll()
    h.requests = []
    h.game.key(keyCode: 20, command: false, shift: false, now: t0)  // 3
    #expect(h.game.session.board?.puzzle.level == .hard)
    #expect(!h.game.isReady(.hard) && h.requests == [.hard])
}

// MARK: Play and stats

@Test func aWinIsRecordedWithItsTime() {
    let h = Harness()
    h.readyAll()
    h.game.click(level: .easy, now: t0)
    h.game.key(keyCode: 7, command: false, shift: false, now: t0)  // x opens the start
    h.game.tick(5, now: t0)                                         // capped at one second
    h.game.tick(0.5, now: t0)
    h.game.click(cell: 11, flag: false, now: t0)
    #expect(h.game.session.screen == .picker(justWon: MinesweeperWin(level: .easy, time: 1.5)))
    #expect(h.game.store.stats(.easy) == MinesweeperStats(played: 1, won: 1, best: 1.5))
    #expect(h.game.store.totalWon == 1)
    #expect(h.saved == h.game.session)
}

@Test func aLossCountsAsPlayedAndAnyKeyReturnsToThePicker() {
    let h = Harness()
    h.readyAll()
    h.game.click(level: .medium, now: t0)
    h.game.click(cell: 8, flag: false, now: t0)
    #expect(h.game.session.screen == .lost)
    #expect(h.game.store.stats(.medium) == MinesweeperStats(played: 1, won: 0, best: nil))
    #expect(MinesweeperText.keyHints(h.game.session) == [KeyHint("1-3", "start a board")])
    h.game.key(keyCode: 7, command: false, shift: false, now: t0)
    #expect(h.game.session.screen == .picker(justWon: nil))
}

@Test func aClickAwayFromTheBoardAlsoLeavesALoss() {
    let h = Harness()
    h.readyAll()
    h.game.click(level: .medium, now: t0)
    h.game.click(cell: 8, flag: false, now: t0)
    h.game.dismissLoss(now: t0)
    #expect(h.game.session.screen == .picker(justWon: nil) && h.game.store.stats(.medium).played == 1)
}

@Test func rightClicksFlag() {
    let h = Harness()
    h.readyAll()
    h.game.click(level: .easy, now: t0)
    h.game.click(cell: 3, flag: true, now: t0)
    #expect(h.game.session.board?.flags == [3])
    #expect(h.saved.board?.flags == [3])                           // every move is saved
}

@Test func abandonIsntCountedAndAPanelKeyCancelsIt() {
    let h = Harness()
    h.readyAll()
    h.game.click(level: .easy, now: t0)
    #expect(h.game.usesCommandKey(keyCode: 45, shift: false) && !h.game.usesCommandKey(keyCode: 6, shift: false))
    h.game.key(keyCode: 45, command: true, shift: false, now: t0)
    #expect(h.game.session.screen == .confirmingAbandon)
    h.game.panelKey(now: t0)
    #expect(h.game.session.screen == .playing && h.saved.screen == .playing)
    h.game.key(keyCode: 45, command: true, shift: false, now: t0)
    h.game.leave(now: t0)                                           // hiding the panel cancels too
    #expect(h.game.session.screen == .playing)
    h.game.key(keyCode: 45, command: true, shift: false, now: t0)
    h.game.key(keyCode: 45, command: true, shift: false, now: t0)
    #expect(h.game.session.screen == .picker(justWon: nil))
    #expect(h.game.store.stats(.easy) == MinesweeperStats())
}

@Test func timeIsSavedEveryTenSecondsAndOnLeave() {
    let h = Harness()
    h.readyAll()
    h.game.click(level: .easy, now: t0)
    h.game.tick(1, now: t0.addingTimeInterval(1))
    #expect(h.saved.board?.elapsed == 0)
    h.game.tick(1, now: t0.addingTimeInterval(11))                 // within the idle cutoff? 11 s since input
    #expect(h.saved.board?.elapsed == 2)
    h.game.tick(1, now: t0.addingTimeInterval(12))
    h.game.leave(now: t0.addingTimeInterval(12))
    #expect(h.saved.board?.elapsed == 3)
}

@Test func aConfirmIsNeverRestored() {
    let h = Harness()
    h.readyAll()
    h.game.click(level: .easy, now: t0)
    h.game.key(keyCode: 45, command: true, shift: false, now: t0)
    #expect(h.saved.screen == .confirmingAbandon)
    let again = MinesweeperGame(store: MinesweeperStore(file: h.file)) { _ in }
    #expect(again.session.screen == .playing)
}

// MARK: Store

@Test func storeRoundTripsEverything() throws {
    let file = tempFile()
    let store = MinesweeperStore(file: file)
    var s = MinesweeperSession()
    s.start(puzzle(.easy))
    _ = s.handle(.open, now: t0)
    _ = s.handle(.flagCell(3), now: t0)
    s.tick(1, now: t0)
    store.session = s
    let ready = try #require(MinesweeperGenerator.make(level: .hard, seed: 5))
    store.setReady(ready)
    store.recordWin(MinesweeperWin(level: .medium, time: 90))
    store.recordWin(MinesweeperWin(level: .medium, time: 70))
    store.recordLoss(.medium)

    let reloaded = MinesweeperStore(file: file)
    #expect(reloaded.session == s)
    #expect(reloaded.session.board?.opened == [0, 1, 2, 4, 5, 6] && reloaded.session.board?.elapsed == 1)
    #expect(reloaded.ready(.hard) == ready)
    #expect(reloaded.stats(.medium) == MinesweeperStats(played: 3, won: 2, best: 70))
    #expect(reloaded.takeReady(.hard) == ready && MinesweeperStore(file: file).ready(.hard) == nil)
}

@Test func aCorruptMinesweeperFileIsSetAside() throws {
    let file = tempFile()
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: file)
    let store = MinesweeperStore(file: file)
    #expect(store.session == MinesweeperSession() && store.totalWon == 0)
    let bad = file.deletingLastPathComponent().appendingPathComponent("minesweeper.json.bad")
    #expect(try String(contentsOf: bad, encoding: .utf8) == "not json")
}

@Test func aMineOutsideTheBoardIsACorruptFile() throws {
    let file = tempFile()
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    let json = #"{"ready":{"easy":{"level":"easy","start":40,"field":{"cols":9,"rows":9,"mines":[500]}}},"stats":{},"session":{"screen":{"picker":{}}}}"#
    try Data(json.utf8).write(to: file)
    _ = MinesweeperStore(file: file)
    #expect(FileManager.default.fileExists(atPath: file.path + ".bad"))
}

@Test func aReadyBoardThatNeedsAGuessIsDiscarded() throws {
    let file = tempFile()
    let store = MinesweeperStore(file: file)
    let good = try #require(MinesweeperGenerator.make(level: .easy, seed: 1))
    store.setReady(good)
    store.setReady(puzzle(.medium))                                  // wrong size for medium
    let reloaded = MinesweeperStore(file: file)
    #expect(reloaded.ready(.easy) == good && reloaded.ready(.medium) == nil)
}

// MARK: Text

@Test func headerAndPickerText() {
    var s = MinesweeperSession()
    #expect(MinesweeperText.headerRight(s, totalWon: 4) == "4 cleared")
    s.start(puzzle(.easy))
    _ = s.handle(.flagCell(3), now: t0)
    s.tick(1, now: t0)
    #expect(MinesweeperText.headerRight(s, totalWon: 4) == "1 mine · 0:01")
    #expect(MinesweeperText.keyHints(s).map { "\($0.key) \($0.words)" }.joined(separator: "   ") == "↑↓←→ move   x open   z flag")
    #expect(MinesweeperText.pickerRow(.easy, stats: MinesweeperStats(played: 5, won: 3, best: 42), ready: true)
        == "1  easy       3/5 won · best  0:42")
    #expect(MinesweeperText.pickerRow(.hard, stats: MinesweeperStats(), ready: true) == "3  hard       0/0 won")
    #expect(MinesweeperText.pickerRow(.medium, stats: MinesweeperStats(), ready: false) == "2  medium    making…")
    #expect(MinesweeperText.wonLine(MinesweeperWin(level: .medium, time: 83), best: 70) == "✓ Cleared in 1:23 · medium · best 1:10")
    #expect(MinesweeperText.keyHints(MinesweeperSession()) == [KeyHint("1-3", "start a board")])
}
