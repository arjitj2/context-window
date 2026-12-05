/// Makes Sudoku puzzles with exactly one solution, deterministically from a
/// random number generator (use `SplitMix64` with a seed for repeatable output).
public enum SudokuGenerator {
    /// A random complete, valid grid.
    public static func filledGrid<R: RandomNumberGenerator>(using rng: inout R) -> SudokuGrid {
        var grid = SudokuGrid(cells: Array(repeating: 0, count: 81))
        let filled = fill(&grid, from: 0, using: &rng)
        precondition(filled, "an empty grid always has a solution")
        return grid
    }

    /// Removes clues from `solution`, visiting cells in random order. A clue is
    /// removed only if the result still has exactly one solution and
    /// `keep(result)` is true. Pass `keepProvesUnique` when `keep` only accepts
    /// puzzles with one solution, to skip the separate uniqueness count.
    public static func dig<R: RandomNumberGenerator>(
        _ solution: SudokuGrid,
        using rng: inout R,
        keepProvesUnique: Bool = false,
        keep: (SudokuGrid) -> Bool = { _ in true }
    ) -> SudokuGrid {
        var puzzle = solution
        for i in Array(0..<81).shuffled(using: &rng) where puzzle[i] != 0 {
            let clue = puzzle[i]
            puzzle[i] = 0
            if !keep(puzzle) || (!keepProvesUnique && SudokuSolver.countSolutions(puzzle, limit: 2) != 1) {
                puzzle[i] = clue
            }
        }
        return puzzle
    }

    /// A unique puzzle graded exactly `level`, or nil if none appears within
    /// `maxAttempts`. Each attempt fills a grid and digs it, keeping only
    /// removals that leave the puzzle solvable with `level`'s techniques; the attempt counts
    /// when the dug puzzle grades exactly `level`. Deterministic for a seed.
    public static func make(level: SudokuLevel, seed: UInt64, maxAttempts: Int = 300) -> SudokuPuzzle? {
        var rng = SplitMix64(seed: seed)
        for _ in 0..<maxAttempts {
            let solution = filledGrid(using: &rng)
            // `level(of:) <= level`, checked with only the techniques that bound it.
            let bound = switch level {
            case .easy: SudokuGrader.singles
            case .medium: SudokuGrader.medium
            case .hard: SudokuGrader.hard
            }
            // Every grader deduction holds in every solution, so a grid the
            // techniques fill is the only solution: no separate count needed.
            let clues = dig(solution, using: &rng, keepProvesUnique: true, keep: { SudokuGrader.isSolvable($0, with: bound) })
            if SudokuGrader.level(of: clues) == level {
                return SudokuPuzzle(clues: clues, solution: solution, level: level)
            }
        }
        return nil
    }

    /// Fills cells from `index` onward with random digits, backtracking on dead ends.
    private static func fill<R: RandomNumberGenerator>(_ grid: inout SudokuGrid, from index: Int, using rng: inout R) -> Bool {
        if index == 81 { return true }
        let peers = SudokuGrid.peers(of: index)
        for d in Array(1...9).shuffled(using: &rng) where !peers.contains(where: { grid[$0] == d }) {
            grid[index] = d
            if fill(&grid, from: index + 1, using: &rng) { return true }
        }
        grid[index] = 0
        return false
    }
}
