import Foundation
import Testing
@testable import ContextWindowGames

private func board(_ rows: [[Int]], score: Int = 0, moves: Int = 0) -> MergeBoard {
    MergeBoard(cells: rows.flatMap { $0 }, score: score, moves: moves)
}

private func rows(_ b: MergeBoard) -> [[Int]] {
    (0..<4).map { Array(b.cells[$0 * 4..<($0 + 1) * 4]) }
}

private func tempFile() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("merge-\(UUID().uuidString).json")
}

// MARK: Sliding

@Test func mergeSlidesLeftAndMergesEachPairOnce() {
    let b = board([[2, 2, 2, 2], [2, 2, 4, 0], [0, 0, 0, 2], [4, 0, 4, 8]])
    let next = b.slid(.left)!
    #expect(rows(next) == [[4, 4, 0, 0], [4, 4, 0, 0], [2, 0, 0, 0], [8, 8, 0, 0]])
    #expect(next.score == 4 + 4 + 4 + 8)
    #expect(next.moves == 1)
}

@Test func mergeMergesThePairNearestTheWallFirst() {
    let b = board([[2, 2, 2, 0], [0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]])
    #expect(rows(b.slid(.left)!)[0] == [4, 2, 0, 0])
    #expect(rows(b.slid(.right)!)[0] == [0, 0, 2, 4])
}

@Test func mergeANewTileDoesNotMergeAgainInTheSameSlide() {
    let b = board([[4, 2, 2, 0], [0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]])
    #expect(rows(b.slid(.left)!)[0] == [4, 4, 0, 0])
}

@Test func mergeSlidesUpAndDown() {
    let b = board([[2, 0, 0, 0], [2, 0, 0, 0], [4, 0, 0, 0], [0, 0, 0, 8]])
    #expect(rows(b.slid(.up)!) == [[4, 0, 0, 8], [4, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]])
    #expect(rows(b.slid(.down)!) == [[0, 0, 0, 0], [0, 0, 0, 0], [4, 0, 0, 0], [4, 0, 0, 8]])
}

@Test func mergeASlideThatMovesNothingIsNil() {
    let b = board([[2, 4, 0, 0], [8, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]])
    #expect(b.slid(.left) == nil)
    #expect(b.slid(.up) == nil)
    #expect(b.slid(.right) != nil)
}

@Test func mergeCanMoveUntilFullWithNoEqualNeighbours() {
    let stuck = board([[2, 4, 2, 4], [4, 2, 4, 2], [2, 4, 2, 4], [4, 2, 4, 2]])
    #expect(!stuck.canMove)
    for d in MergeDirection.allCases { #expect(stuck.slid(d) == nil) }
    let pair = board([[2, 4, 2, 4], [4, 2, 4, 2], [2, 4, 2, 4], [4, 2, 4, 4]])
    #expect(pair.canMove)
    var gap = stuck
    gap.cells[5] = 0
    #expect(gap.canMove)
}

@Test func mergeSpawnsATwoOrFourOnAnEmptyCell() {
    var rng = SplitMix64(seed: 7)
    var counts = [2: 0, 4: 0]
    for _ in 0..<400 {
        var b = board([[2, 4, 2, 4], [4, 2, 4, 2], [2, 4, 0, 4], [4, 2, 4, 2]])
        b.spawn(using: &rng)
        #expect(b.cells[10] == 2 || b.cells[10] == 4)
        counts[b.cells[10], default: 0] += 1
    }
    #expect(counts[2]! > counts[4]! * 4)
    #expect(counts[4]! > 0)
}

@Test func mergeStartsWithTwoTiles() {
    var rng = SplitMix64(seed: 1)
    let b = MergeBoard.start(using: &rng)
    #expect(b.cells.filter { $0 != 0 }.count == 2)
    #expect(b.score == 0)
    #expect(b.moves == 0)
}

// MARK: The game

@Test func mergeGameSlideAddsATileAndSaves() {
    let file = tempFile()
    let game = MergeGame(store: MergeStore(file: file), seed: 3)
    let before = game.board
    let direction = MergeDirection.allCases.first { before.slid($0) != nil }!
    game.handle(.slide(direction))
    #expect(game.board.moves == 1)
    #expect(game.board.cells.filter { $0 != 0 }.count == before.slid(direction)!.cells.filter { $0 != 0 }.count + 1)
    #expect(game.previous == before)

    let reopened = MergeGame(store: MergeStore(file: file), seed: 99)
    #expect(reopened.board == game.board)
    #expect(reopened.previous == before)
}

@Test func mergeGameUndoGoesBackOneSlide() {
    let game = MergeGame(store: MergeStore(file: tempFile()), seed: 3)
    let start = game.board
    let direction = MergeDirection.allCases.first { start.slid($0) != nil }!
    game.handle(.slide(direction))
    game.handle(.undo)
    #expect(game.board == start)
    #expect(game.previous == nil)
    game.handle(.undo)
    #expect(game.board == start)
}

@Test func mergeGameNewGameConfirmsOnceThereIsASlide() {
    let game = MergeGame(store: MergeStore(file: tempFile()), seed: 3)
    // No slide yet: ⌘N starts over at once.
    game.handle(.newGame)
    #expect(!game.confirmingAbandon)
    let direction = MergeDirection.allCases.first { game.board.slid($0) != nil }!
    game.handle(.slide(direction))
    let played = game.board
    game.handle(.newGame)
    #expect(game.confirmingAbandon)
    #expect(game.board == played)
    // Any other key only cancels.
    game.handle(.slide(.left))
    #expect(!game.confirmingAbandon)
    #expect(game.board == played)
    game.handle(.newGame)
    game.handle(.newGame)
    #expect(!game.confirmingAbandon)
    #expect(game.board.moves == 0)
    #expect(game.store.best >= played.score)
}

@Test func mergeGamePanelKeyCancelsTheConfirmation() {
    let game = MergeGame(store: MergeStore(file: tempFile()), seed: 3)
    let direction = MergeDirection.allCases.first { game.board.slid($0) != nil }!
    game.handle(.slide(direction))
    game.handle(.newGame)
    game.panelKey(now: Date())
    #expect(!game.confirmingAbandon)
    game.handle(.newGame)
    game.leave(now: Date())
    #expect(!game.confirmingAbandon)
}

@Test func mergeGamePlaysUntilNoMovesThenXStartsOver() {
    let game = MergeGame(store: MergeStore(file: tempFile()), seed: 5)
    // Cycle through the directions until the board locks up.
    var turns = 0
    while !game.isOver, turns < 20_000 {
        for d in [MergeDirection.down, .left, .right, .up] where !game.isOver {
            game.handle(.slide(d))
        }
        turns += 1
    }
    #expect(game.isOver)
    #expect(game.store.finished == 1)
    #expect(game.store.best == game.board.score)
    #expect(game.store.highestTile == game.board.highest)
    #expect(game.keyHints.first == KeyHint("x", "new game"))
    let over = game.board
    game.handle(.slide(.left))
    #expect(game.board == over)
    game.handle(.again)
    #expect(!game.isOver)
    #expect(game.board.moves == 0)
}

@Test func mergeGameXDoesNothingMidGame() {
    let game = MergeGame(store: MergeStore(file: tempFile()), seed: 3)
    let start = game.board
    game.handle(.again)
    #expect(game.board == start)
}

@Test func mergeKeys() {
    #expect(MergeKeys.input(keyCode: 123, command: false, shift: false) == .slide(.left))
    #expect(MergeKeys.input(keyCode: 124, command: false, shift: false) == .slide(.right))
    #expect(MergeKeys.input(keyCode: 125, command: false, shift: false) == .slide(.down))
    #expect(MergeKeys.input(keyCode: 126, command: false, shift: false) == .slide(.up))
    #expect(MergeKeys.input(keyCode: 6, command: true, shift: false) == .undo)
    #expect(MergeKeys.input(keyCode: 45, command: true, shift: false) == .newGame)
    #expect(MergeKeys.input(keyCode: 7, command: false, shift: false) == .again)
    #expect(MergeKeys.input(keyCode: 6, command: true, shift: true) == nil)
    #expect(MergeKeys.input(keyCode: 6, command: false, shift: false) == nil)
    #expect(MergeKeys.input(keyCode: 49, command: false, shift: false) == nil)
}

@Test func mergeStoreSetsAsideAnUnreadableFile() throws {
    let file = tempFile()
    try Data("not json".utf8).write(to: file)
    let store = MergeStore(file: file)
    #expect(store.board == nil)
    #expect(FileManager.default.fileExists(atPath: file.path + ".bad"))
}

@Test func mergeStoreRejectsABoardThatIsNotPowersOfTwo() throws {
    let file = tempFile()
    try Data(#"{"best":0,"finished":0,"highestTile":0,"board":{"cells":[3,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"score":0,"moves":0}}"#.utf8)
        .write(to: file)
    #expect(MergeStore(file: file).board == nil)
}

@Test func mergeHeaderGroupsThousands() {
    #expect(MergeText.headerRight(score: 1240, best: 1_005_312) == "1,240 · best 1,005,312")
    #expect(MergeText.grouped(0) == "0")
    #expect(MergeText.grouped(999) == "999")
}
