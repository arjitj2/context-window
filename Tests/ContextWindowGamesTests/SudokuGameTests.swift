import Foundation
import Testing
@testable import ContextWindowGames

private let wiki = "53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79"
private let t0 = Date(timeIntervalSince1970: 1_000_000)

private func tempFile() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("sudoku.json")
}

private func puzzle(_ level: SudokuLevel) throws -> SudokuPuzzle {
    let clues = try #require(SudokuGrid(string: wiki))
    return SudokuPuzzle(clues: clues, solution: try #require(SudokuSolver.solve(clues)), level: level)
}

/// A game on a fresh file, with every level ready and the requests it made recorded.
private final class Harness {
    let file = tempFile()
    var requests: [SudokuLevel] = []
    lazy var game = SudokuGame(store: SudokuStore(file: file)) { [unowned self] in self.requests.append($0) }

    func readyAll() throws {
        for level in SudokuLevel.allCases { game.puzzleMade(try puzzle(level), for: level, now: t0) }
    }

    func playing() throws -> SudokuGame {
        try readyAll()
        game.click(level: .easy, now: t0)
        return game
    }

    var saved: SudokuSession { SudokuStore(file: file).session }
}

// MARK: Generation

@Test func asksForEveryMissingLevelOnceAndRetriesFailures() throws {
    let h = Harness()
    _ = h.game
    #expect(h.requests == [.easy, .medium, .hard])
    #expect(!h.game.isReady(.medium))
    h.game.click(level: .medium, now: t0)                  // still making: asks nothing new
    #expect(h.requests.count == 3)
    h.game.puzzleMade(nil, for: .hard, now: t0)            // gave up: asked again
    #expect(h.requests.last == .hard && h.requests.count == 4)
    h.game.puzzleMade(try puzzle(.easy), for: .easy, now: t0)
    #expect(h.game.isReady(.easy) && h.game.session.board == nil)
}

@Test func startingALevelUsesItsReadyPuzzleAndAsksForTheNext() throws {
    let h = Harness()
    try h.readyAll()
    h.requests = []
    h.game.click(level: .hard, now: t0)                    // a picker row click starts that level
    #expect(h.game.session.screen == .playing && h.game.session.board?.puzzle.level == .hard)
    #expect(!h.game.isReady(.hard) && h.requests == [.hard])
    #expect(h.saved == h.game.session)
}

@Test func aLevelPickedWhileMakingStartsWhenItArrives() throws {
    let h = Harness()
    #expect(h.game.key(keyCode: 19, command: false, shift: false, now: t0))   // 2: medium, still making
    #expect(h.game.session.board == nil)
    h.game.puzzleMade(try puzzle(.medium), for: .medium, now: t0)
    #expect(h.game.session.board?.puzzle.level == .medium)
    #expect(!h.game.isReady(.medium) && h.requests.filter { $0 == .medium }.count == 2)
}

// MARK: Timer

@Test func timerRunsAfterTakingTheKeyboardWithoutABoardKey() throws {
    let h = Harness()
    _ = try h.playing()
    let reloaded = SudokuGame(store: SudokuStore(file: h.file)) { _ in }       // a restart: no input yet
    reloaded.tick(1, now: t0.addingTimeInterval(500))
    #expect(reloaded.session.board?.elapsed == 0)
    reloaded.noteActivity(now: t0.addingTimeInterval(500))                    // the panel took the keyboard
    reloaded.tick(1, now: t0.addingTimeInterval(501))
    #expect(reloaded.session.board?.elapsed == 1)
    reloaded.tick(1, now: t0.addingTimeInterval(561))                         // a minute without keys
    #expect(reloaded.session.board?.elapsed == 1)
    reloaded.panelKey(now: t0.addingTimeInterval(570))                        // any panel key counts too
    reloaded.tick(1, now: t0.addingTimeInterval(571))
    #expect(reloaded.session.board?.elapsed == 2)
}

@Test func aLongGapBetweenTicksIsNotCounted() throws {
    let game = try Harness().playing()
    game.tick(300, now: t0.addingTimeInterval(1))          // first tick after the panel was hidden a while
    #expect(game.session.board?.elapsed == SudokuGame.maxTick)
}

@Test func unusedKeysStillCountAsActivity() throws {
    let game = try Harness().playing()
    game.tick(1, now: t0.addingTimeInterval(100))
    #expect(game.session.board?.elapsed == 0)
    #expect(!game.key(keyCode: 0, command: false, shift: false, now: t0.addingTimeInterval(100)))   // "a"
    game.tick(1, now: t0.addingTimeInterval(101))
    #expect(game.session.board?.elapsed == 1)
}

// MARK: Saving

@Test func timeIsSavedEveryTenSecondsNotEveryTick() throws {
    let h = Harness()
    let game = try h.playing()
    for i in 1...9 { game.tick(1, now: t0.addingTimeInterval(Double(i))) }
    #expect(h.saved.board?.elapsed == 0)                   // ticks within 10 s of the last save
    game.tick(1, now: t0.addingTimeInterval(10))
    #expect(h.saved.board?.elapsed == 10)
    game.tick(1, now: t0.addingTimeInterval(11))
    #expect(h.saved.board?.elapsed == 10)
    game.leave(now: t0.addingTimeInterval(12))             // panel hid or game switched
    #expect(h.saved.board?.elapsed == 11)
}

@Test func everyMoveIsSavedAtOnce() throws {
    let h = Harness()
    let game = try h.playing()
    game.click(cell: 2, now: t0)
    #expect(game.key(keyCode: 21, command: false, shift: false, now: t0))   // 4
    #expect(h.saved.board?.value(at: 2) == 4)
    #expect(game.key(keyCode: 6, command: true, shift: false, now: t0))     // ⌘Z
    #expect(h.saved.board?.value(at: 2) == 0)
}

@Test func solvingRecordsStats() throws {
    let h = Harness()
    let game = try h.playing()
    let solution = try puzzle(.easy).solution
    for i in 0..<81 where !(game.session.board?.isClue(i) ?? true) {
        game.click(cell: i, now: t0)
        game.handle(.digit(solution[i]), now: t0)
    }
    #expect(game.session.screen == .picker(justSolved: SolveSummary(level: .easy, time: 0)))
    #expect(SudokuStore(file: h.file).stats(.easy).solved == 1)
}

// MARK: Abandon

@Test func panelKeysAndLeavingCancelTheAbandonConfirm() throws {
    let game = try Harness().playing()
    #expect(game.key(keyCode: 45, command: true, shift: false, now: t0))    // ⌘N
    #expect(game.session.screen == .confirmingAbandon)
    game.panelKey(now: t0)                                                   // e.g. Tab
    #expect(game.session.screen == .playing && game.session.board != nil)
    game.key(keyCode: 45, command: true, shift: false, now: t0)
    game.leave(now: t0)
    #expect(game.session.screen == .playing)
}

@Test func aSavedConfirmIsNotRestored() throws {
    let h = Harness()
    let game = try h.playing()
    game.key(keyCode: 45, command: true, shift: false, now: t0)
    #expect(h.saved.screen == .confirmingAbandon)          // saved as a move
    let reloaded = SudokuGame(store: SudokuStore(file: h.file)) { _ in }
    #expect(reloaded.session.screen == .playing)
    reloaded.key(keyCode: 45, command: true, shift: false, now: t0)        // a single ⌘N never abandons
    #expect(reloaded.session.board != nil)
}
