import Testing
@testable import ContextWindowGames

@Test(arguments: MinesweeperLevel.allCases)
func everyGeneratedBoardIsSolvedFromItsZeroStart(level: MinesweeperLevel) throws {
    for seed in UInt64(1)...150 {
        let p = try #require(MinesweeperGenerator.make(level: level, seed: seed))
        #expect(p.level == level)
        #expect(p.field.cols == level.cols && p.field.rows == level.rows && p.field.mines.count == level.mineCount)
        #expect(!p.field.isMine(p.start) && p.field.number(at: p.start) == 0)
        #expect(MinesweeperSolver.solves(p.field, from: p.start))
        #expect(p.isValid)
    }
}

@Test func generationIsDeterministicForASeed() {
    for level in MinesweeperLevel.allCases {
        #expect(MinesweeperGenerator.make(level: level, seed: 9) == MinesweeperGenerator.make(level: level, seed: 9))
    }
    #expect(MinesweeperGenerator.make(level: .hard, seed: 9) != MinesweeperGenerator.make(level: .hard, seed: 10))
}

@Test func theStartIsOffTheEdgeWithAClearRing() {
    var rng = SplitMix64(seed: 3)
    for _ in 0..<200 {
        let p = MinesweeperGenerator.layout(.hard, using: &rng)
        let row = p.start / p.field.cols, col = p.start % p.field.cols
        #expect((1..<(p.field.rows - 1)).contains(row) && (1..<(p.field.cols - 1)).contains(col))
        #expect(p.field.neighbors(of: p.start).count == 8)
        #expect(!p.field.neighbors(of: p.start).contains(where: p.field.isMine))
    }
}

@Test func levelsHaveTheirSizes() {
    #expect(MinesweeperLevel.allCases.map { [$0.cols, $0.rows, $0.mineCount] } == [[9, 9, 10], [12, 12, 22], [16, 12, 36]])
    #expect(MinesweeperLevel(number: 3) == .hard && MinesweeperLevel(number: 4) == nil)
}
