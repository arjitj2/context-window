import Foundation
import Testing
@testable import ContextWindowGames

private func board(_ rows: [[Int]]) -> MergeBoard {
    MergeBoard(cells: rows.flatMap { $0 })
}

private func tempFile() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("merge-anim-\(UUID().uuidString).json")
}

private func sorted(_ tiles: [MergeTile]) -> [MergeTile] {
    tiles.sorted { ($0.row, $0.col, $0.value) < ($1.row, $1.col, $1.value) }
}

/// A board some way into a game, from a seed.
private func randomBoard(seed: UInt64) -> MergeBoard {
    var rng = SplitMix64(seed: seed)
    var b = MergeBoard()
    let fill = Int.random(in: 4...14, using: &rng)
    for _ in 0..<fill {
        b.spawn(using: &rng)
        if let cell = b.cells.indices.filter({ b.cells[$0] != 0 }).randomElement(using: &rng), Bool.random(using: &rng) {
            b.cells[cell] *= [1, 2, 4][Int.random(in: 0..<3, using: &rng)]
        }
    }
    return b
}

// MARK: Tile moves

@Test func mergeMovesLeftTrackEveryTile() {
    let b = board([[2, 2, 2, 2], [0, 4, 0, 4], [8, 0, 0, 2], [0, 0, 0, 0]])
    let (next, moves) = b.slide(.left)!
    #expect(moves == [
        MergeTileMove(from: 0, to: 0, value: 2, merges: true), MergeTileMove(from: 1, to: 0, value: 2, merges: true),
        MergeTileMove(from: 2, to: 1, value: 2, merges: true), MergeTileMove(from: 3, to: 1, value: 2, merges: true),
        MergeTileMove(from: 5, to: 4, value: 4, merges: true), MergeTileMove(from: 7, to: 4, value: 4, merges: true),
        MergeTileMove(from: 8, to: 8, value: 8, merges: false), MergeTileMove(from: 11, to: 9, value: 2, merges: false),
    ])
    #expect(next == b.slid(.left))
}

@Test func mergeMovesRightUpAndDown() {
    let b = board([[2, 0, 2, 4], [0, 0, 0, 0], [2, 0, 0, 0], [0, 0, 0, 8]])
    #expect(b.slide(.right)!.moves == [
        MergeTileMove(from: 3, to: 3, value: 4, merges: false),
        MergeTileMove(from: 2, to: 2, value: 2, merges: true), MergeTileMove(from: 0, to: 2, value: 2, merges: true),
        MergeTileMove(from: 8, to: 11, value: 2, merges: false),
        MergeTileMove(from: 15, to: 15, value: 8, merges: false),
    ])
    #expect(b.slide(.up)!.moves == [
        MergeTileMove(from: 0, to: 0, value: 2, merges: true), MergeTileMove(from: 8, to: 0, value: 2, merges: true),
        MergeTileMove(from: 2, to: 2, value: 2, merges: false),
        MergeTileMove(from: 3, to: 3, value: 4, merges: false), MergeTileMove(from: 15, to: 7, value: 8, merges: false),
    ])
    #expect(b.slide(.down)!.moves == [
        MergeTileMove(from: 8, to: 12, value: 2, merges: true), MergeTileMove(from: 0, to: 12, value: 2, merges: true),
        MergeTileMove(from: 2, to: 14, value: 2, merges: false),
        MergeTileMove(from: 15, to: 15, value: 8, merges: false), MergeTileMove(from: 3, to: 11, value: 4, merges: false),
    ])
}

@Test(arguments: MergeDirection.allCases)
func mergeMovesAccountForEveryTileAndEndOnTheNewBoard(_ direction: MergeDirection) {
    var checked = 0
    for seed in UInt64(0)..<300 {
        let b = randomBoard(seed: seed)
        guard let (next, moves) = b.slide(direction) else { continue }
        checked += 1
        // Every tile of the old board moves exactly once, with its value.
        #expect(moves.map(\.from).sorted() == b.cells.indices.filter { b.cells[$0] != 0 })
        for m in moves {
            #expect(m.value == b.cells[m.from])
            // Along its own line, toward the wall, never past another tile's cell.
            let (fr, fc, tr, tc) = (m.from / 4, m.from % 4, m.to / 4, m.to % 4)
            switch direction {
            case .left: #expect(fr == tr && tc <= fc)
            case .right: #expect(fr == tr && tc >= fc)
            case .up: #expect(fc == tc && tr <= fr)
            case .down: #expect(fc == tc && tr >= fr)
            }
            if m.merges {
                #expect(moves.filter { $0.to == m.to && $0.merges }.count == 2)
                #expect(next.cells[m.to] == m.value * 2)
            } else {
                #expect(moves.filter { $0.to == m.to }.count == 1)
                #expect(next.cells[m.to] == m.value)
            }
        }
        // The last frame is the new board exactly; the first is the old one.
        let animation = MergeAnimation(moves: moves, spawned: nil)
        #expect(sorted(animation.tiles(at: MergeAnimation.duration)) == sorted(MergeTile.tiles(of: next)))
        #expect(sorted(animation.tiles(at: 0)) == sorted(MergeTile.tiles(of: b)))
    }
    #expect(checked > 100)
}

// MARK: Timing

@Test func mergeAnimationSlidesWithEaseOutThenPopsAndGrowsTheNewTile() {
    let b = board([[0, 2, 0, 2], [0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]])
    let (_, moves) = b.slide(.left)!
    let animation = MergeAnimation(moves: moves, spawned: (cell: 15, value: 4))
    let slide = MergeAnimation.slideDuration

    // Halfway through the slide's time, past halfway in distance (ease-out); no new tile yet.
    let mid = animation.tiles(at: slide / 2)
    // The tiles from columns 1 and 3 both head for column 0: 7/8 of the way there at half the time.
    let cols = mid.map(\.col).sorted()
    #expect(cols.count == 2)
    #expect(abs(cols[0] - 0.125) < 1e-9 && abs(cols[1] - 0.375) < 1e-9)
    #expect(mid.allSatisfy { $0.scale == 1 && $0.row == 0 })
    #expect(!mid.contains { $0.value == 4 })

    // Right after: one merged 4 at the wall, popping, and the new tile small.
    let popTop = animation.tiles(at: slide + MergeAnimation.popDuration / 2)
    let merged = popTop.first { $0.row == 0 && $0.col == 0 }!
    #expect(merged.value == 4)
    #expect(merged.scale >= 1.15 && merged.scale <= 1.2)
    let start = animation.tiles(at: slide)
    #expect(start.first { $0.row == 3 && $0.col == 3 }!.scale == MergeAnimation.appearScale)
    #expect(popTop.first { $0.row == 3 && $0.col == 3 }!.scale < 1)

    // At the end everything is full size.
    #expect(animation.tiles(at: MergeAnimation.duration).allSatisfy { $0.scale == 1 })
    #expect(MergeAnimation.duration < 0.3)
}

@Test func mergeAnimationEaseOut() {
    #expect(MergeAnimation.easeOut(0) == 0)
    #expect(MergeAnimation.easeOut(1) == 1)
    #expect(MergeAnimation.easeOut(0.5) > 0.5)
    #expect(MergeAnimation.easeOut(0.3) < MergeAnimation.easeOut(0.6))
}

// MARK: The game

@Test func mergeGameAnimatesASlideOverTheNewBoard() {
    let file = tempFile()
    let game = MergeGame(store: MergeStore(file: file), seed: 3)
    #expect(game.animation == nil)
    let before = game.board
    let direction = MergeDirection.allCases.first { before.slid($0) != nil }!
    game.handle(.slide(direction))

    // The board and its file change at once; the animation only draws.
    #expect(game.board != before)
    #expect(MergeStore(file: file).board == game.board)
    let animation = game.animation!
    #expect(animation.elapsed == 0)
    #expect(sorted(game.tiles) == sorted(MergeTile.tiles(of: before)))
    #expect(game.board.cells[animation.spawned!.cell] == animation.spawned!.value)

    game.tick(MergeAnimation.slideDuration / 2, now: Date())
    #expect(game.animation?.elapsed == MergeAnimation.slideDuration / 2)
    game.tick(1, now: Date())
    #expect(game.animation == nil)
    #expect(game.tiles == MergeTile.tiles(of: game.board))
}

@Test func mergeGameASlideMidAnimationStartsFromTheNewBoard() {
    let game = MergeGame(store: MergeStore(file: tempFile()), seed: 3)
    let first = MergeDirection.allCases.first { game.board.slid($0) != nil }!
    game.handle(.slide(first))
    game.tick(0.03, now: Date())
    let between = game.board
    let second = MergeDirection.allCases.first { between.slid($0) != nil }!
    game.handle(.slide(second))
    #expect(game.animation?.elapsed == 0)
    #expect(game.animation?.moves == between.slide(second)!.moves)
    #expect(sorted(game.tiles) == sorted(MergeTile.tiles(of: between)))
}

@Test func mergeGameUndoNewGameAndLeavingSkipTheAnimation() {
    let game = MergeGame(store: MergeStore(file: tempFile()), seed: 3)
    func slide() { game.handle(.slide(MergeDirection.allCases.first { game.board.slid($0) != nil }!)) }
    slide()
    game.handle(.undo)
    #expect(game.animation == nil)
    slide()
    game.leave(now: Date())
    #expect(game.animation == nil)
    slide()
    game.handle(.newGame)
    game.handle(.newGame)
    #expect(game.board.moves == 0)
    #expect(game.animation == nil)
}

@Test func mergeGameAnimationLeavesThePlayUnchanged() {
    let ticked = MergeGame(store: MergeStore(file: tempFile()), seed: 11)
    let still = MergeGame(store: MergeStore(file: tempFile()), seed: 11)
    let order: [MergeDirection] = [.left, .down, .right, .down, .up]
    for n in 0..<60 {
        ticked.handle(.slide(order[n % order.count]))
        ticked.tick(0.05, now: Date())
        still.handle(.slide(order[n % order.count]))
        #expect(ticked.board == still.board)
    }
}
