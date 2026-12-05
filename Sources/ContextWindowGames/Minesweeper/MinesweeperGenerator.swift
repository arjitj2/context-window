/// Makes no-guess boards: the start cell is a zero, and the solver clears the
/// whole board from it by logic alone. Deterministic for a seed.
public enum MinesweeperGenerator {
    /// One random board with the start cell and its neighbours kept free of
    /// mines, so the start is a zero. It may or may not need a guess.
    public static func layout<R: RandomNumberGenerator>(_ level: MinesweeperLevel, using rng: inout R) -> MinesweeperPuzzle {
        let cols = level.cols, rows = level.rows
        // The start sits off the edge, so it opens a full ring of cells around it.
        let start = Int.random(in: 1..<(rows - 1), using: &rng) * cols + Int.random(in: 1..<(cols - 1), using: &rng)
        let clear = Set(MinesweeperField.neighbors(of: start, cols: cols, rows: rows) + [start])
        var candidates = (0..<(cols * rows)).filter { !clear.contains($0) }
        candidates.shuffle(using: &rng)
        let field = MinesweeperField(cols: cols, rows: rows, mines: candidates.prefix(level.mineCount))
        return MinesweeperPuzzle(level: level, field: field, start: start)
    }

    /// A no-guess board for `level`, or nil if none appears within `maxAttempts`.
    /// Each attempt lays out a fresh board and keeps it if the solver clears it from its start.
    public static func make(level: MinesweeperLevel, seed: UInt64, maxAttempts: Int = 5000) -> MinesweeperPuzzle? {
        var rng = SplitMix64(seed: seed)
        for _ in 0..<maxAttempts {
            let puzzle = layout(level, using: &rng)
            if MinesweeperSolver.solves(puzzle.field, from: puzzle.start) { return puzzle }
        }
        return nil
    }
}
