/// Backtracking solver over bitmask candidates, always branching on the
/// empty cell with the fewest candidates.
public enum SudokuSolver {
    /// Counts solutions, stopping once `limit` is reached.
    public static func countSolutions(_ grid: SudokuGrid, limit: Int) -> Int {
        guard limit > 0, var state = State(grid) else { return 0 }
        var count = 0
        var ignored: SudokuGrid?
        search(&state, limit: limit, count: &count, first: &ignored)
        return count
    }

    /// The first solution found, or nil if there is none.
    public static func solve(_ grid: SudokuGrid) -> SudokuGrid? {
        guard var state = State(grid) else { return nil }
        var count = 0
        var first: SudokuGrid?
        search(&state, limit: 1, count: &count, first: &first)
        return first
    }

    private static func search(_ s: inout State, limit: Int, count: inout Int, first: inout SudokuGrid?) {
        // Pick the empty cell with the fewest candidates.
        var best = -1
        var bestCount = 10
        var bestMask = 0
        for i in 0..<81 where s.cells[i] == 0 {
            let mask = s.candidates(i)
            let n = mask.nonzeroBitCount
            if n == 0 { return }
            if n < bestCount {
                best = i; bestCount = n; bestMask = mask
                if n == 1 { break }
            }
        }
        if best < 0 {
            count += 1
            if first == nil { first = SudokuGrid(cells: s.cells) }
            return
        }
        var mask = bestMask
        while mask != 0 {
            let bit = mask & -mask
            mask &= mask - 1
            let d = bit.trailingZeroBitCount
            s.set(best, d)
            search(&s, limit: limit, count: &count, first: &first)
            s.unset(best, d)
            if count >= limit { return }
        }
    }

    /// Cells plus used-digit bitmasks per row, column and box (bit d = digit d).
    private struct State {
        var cells: [Int]
        var rows = [Int](repeating: 0, count: 9)
        var cols = [Int](repeating: 0, count: 9)
        var boxes = [Int](repeating: 0, count: 9)

        /// Nil when the givens already break a rule.
        init?(_ grid: SudokuGrid) {
            cells = Array(repeating: 0, count: 81)
            for i in 0..<81 where grid.cells[i] != 0 {
                let d = grid.cells[i]
                guard (1...9).contains(d), candidates(i) & (1 << d) != 0 else { return nil }
                set(i, d)
            }
        }

        func candidates(_ i: Int) -> Int {
            let used = rows[SudokuGrid.row(i)] | cols[SudokuGrid.col(i)] | boxes[SudokuGrid.box(i)]
            return ~used & 0b11_1111_1110
        }

        mutating func set(_ i: Int, _ d: Int) {
            cells[i] = d
            let bit = 1 << d
            rows[SudokuGrid.row(i)] |= bit
            cols[SudokuGrid.col(i)] |= bit
            boxes[SudokuGrid.box(i)] |= bit
        }

        mutating func unset(_ i: Int, _ d: Int) {
            cells[i] = 0
            let bit = ~(1 << d)
            rows[SudokuGrid.row(i)] &= bit
            cols[SudokuGrid.col(i)] &= bit
            boxes[SudokuGrid.box(i)] &= bit
        }
    }
}
