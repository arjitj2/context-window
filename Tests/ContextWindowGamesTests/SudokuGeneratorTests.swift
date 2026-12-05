import Testing
@testable import ContextWindowGames

private let wiki = "53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79"

@Test func parsesAndPrintsGrids() throws {
    let g = try #require(SudokuGrid(string: wiki))
    #expect(g[0] == 5 && g[2] == 0)
    #expect(g.string == wiki)
    #expect(SudokuGrid.peers(of: 0).count == 20)
    #expect(Set(SudokuGrid.peers(of: 40)).contains(80) == false)   // r8c8 is not a peer of r4c4
    #expect(Set(SudokuGrid.peers(of: 40)).contains(30))            // same box (r3c3)
    #expect(SudokuGrid(string: "123") == nil)
}

@Test func solverFindsTheUniqueSolution() throws {
    let g = try #require(SudokuGrid(string: wiki))
    #expect(SudokuSolver.countSolutions(g, limit: 2) == 1)
    let s = try #require(SudokuSolver.solve(g))
    #expect(s.string.hasPrefix("534678912672195348"))
    #expect(s.isComplete && s.isValid())
    #expect(SudokuSolver.countSolutions(SudokuGrid(cells: Array(repeating: 0, count: 81)), limit: 2) == 2)
}

@Test func generatedPuzzlesHaveExactlyOneSolution() {
    for seed: UInt64 in [1, 2, 3, 42, 99] {
        var rng = SplitMix64(seed: seed)
        let full = SudokuGenerator.filledGrid(using: &rng)
        #expect(full.isComplete && full.isValid())
        let puzzle = SudokuGenerator.dig(full, using: &rng)
        #expect(SudokuSolver.countSolutions(puzzle, limit: 2) == 1)
        #expect(SudokuSolver.solve(puzzle) == full)
        #expect(zip(puzzle.cells, full.cells).allSatisfy { $0 == 0 || $0 == $1 })   // clues come from the solution
        #expect(puzzle.cells.filter { $0 != 0 }.count < 40)
    }
}

@Test func sameSeedSamePuzzle() {
    var a = SplitMix64(seed: 7), b = SplitMix64(seed: 7)
    #expect(SudokuGenerator.dig(SudokuGenerator.filledGrid(using: &a), using: &a)
         == SudokuGenerator.dig(SudokuGenerator.filledGrid(using: &b), using: &b))
}

@Test func digKeepsOnlyWhatTheFilterAllows() {
    var rng = SplitMix64(seed: 5)
    let full = SudokuGenerator.filledGrid(using: &rng)
    let puzzle = SudokuGenerator.dig(full, using: &rng, keep: { g in g.cells.filter { $0 == 0 }.count <= 10 })
    #expect(puzzle.cells.filter { $0 == 0 }.count == 10)
}
