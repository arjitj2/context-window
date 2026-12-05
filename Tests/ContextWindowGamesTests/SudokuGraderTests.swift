import Testing
@testable import ContextWindowGames

private let wiki = "53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79"
private let inkala = "8.........36.......7..9.2...5...7.......457.....1...3...1....68..85...1..9....4.."

@Test func gradesKnownPuzzles() throws {
    #expect(SudokuGrader.level(of: try #require(SudokuGrid(string: wiki))) == .easy)
    // Needs chains or trial and error: beyond hard.
    #expect(SudokuGrader.level(of: try #require(SudokuGrid(string: inkala))) == nil)
}

@Test func theLadderNests() {
    #expect(SudokuGrader.singles.isSubset(of: SudokuGrader.medium))
    #expect(SudokuGrader.medium.isSubset(of: SudokuGrader.hard))
    #expect(SudokuGrader.hard.subtracting(SudokuGrader.medium)
         == [.nakedTriple, .hiddenTriple, .xWing, .xyWing, .swordfish])
}

@Test func makesEachLevelWithItsRealDifficulty() throws {
    for level in SudokuLevel.allCases {
        for seed: UInt64 in [1, 2, 3] {
            let p = try #require(SudokuGenerator.make(level: level, seed: seed))
            #expect(p.level == level)
            #expect(SudokuSolver.countSolutions(p.clues, limit: 2) == 1)
            #expect(SudokuSolver.solve(p.clues) == p.solution)
            switch level {
            case .easy: #expect(SudokuGrader.isSolvable(p.clues, with: SudokuGrader.singles))
            case .medium:
                #expect(!SudokuGrader.isSolvable(p.clues, with: SudokuGrader.singles))
                #expect(SudokuGrader.isSolvable(p.clues, with: SudokuGrader.medium))
            case .hard:
                #expect(!SudokuGrader.isSolvable(p.clues, with: SudokuGrader.medium))
                // The hard techniques finish it, and on the true solution: no wrong eliminations.
                #expect(SudokuGrader.solve(p.clues, with: SudokuGrader.hard) == p.solution)
            }
        }
    }
}

@Test func levelsAreOrdered() { #expect(SudokuLevel.easy < .medium && SudokuLevel.medium < .hard) }
