import Foundation

extension SudokuLevel {
    /// The key that starts this level on the picker (1, 2, 3).
    public var number: Int {
        switch self {
        case .easy: 1
        case .medium: 2
        case .hard: 3
        }
    }
}

/// Every string Sudoku shows: header, picker rows, keys line, abandon prompt.
public enum SudokuText {
    public static let title = "Sudoku"
    public static let abandonPrompt = "Abandon this puzzle? ⌘N again to confirm"
    public static let nextPuzzle = "Next puzzle?"

    /// `m:ss` under an hour, `h:mm:ss` from an hour. Whole seconds, rounded down.
    public static func elapsed(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// `12:41 · 38 left` while a board is up; `17 solved` on the picker.
    public static func headerRight(_ session: SudokuSession, totalSolved: Int) -> String {
        guard let board = session.board else { return "\(totalSolved) solved" }
        return "\(elapsed(board.elapsed)) · \(board.emptyCount) left"
    }

    public static func solvedLine(_ s: SolveSummary) -> String {
        "✓ Solved in \(elapsed(s.time)) · \(s.level.rawValue)"
    }

    /// `1  easy     12 solved · best  6:42`, `3  hard      0 solved`, or `2  medium    making…`.
    public static func pickerRow(_ level: SudokuLevel, stats: SudokuStats, ready: Bool) -> String {
        let name = level.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0)
        let head = "\(level.number)  \(name)"
        guard ready else { return head + " making…" }
        var row = head + leftPad("\(stats.solved)", 2) + " solved"
        if let best = stats.best { row += " · best " + leftPad(elapsed(best), 5) }
        return row
    }

    /// Spaces between hints on Sudoku's keys line: two, not the usual three,
    /// so its five hints fit inside the panel's margins.
    public static let keyGap = 2

    /// The keys line: the picker's keys, the board's keys, or, after `?`, the
    /// nudge in their place.
    public static func keyHints(_ session: SudokuSession) -> [KeyHint] {
        if session.board == nil { return [KeyHint("1-3", "start a puzzle")] }
        if let nudge = session.nudge { return [KeyHint("?", nudge)] }
        return [KeyHint("↑↓←→", "move"), KeyHint("1-9", "fill"), KeyHint("⇧1-9", "note"), KeyHint("⌘Z", "undo"),
                KeyHint("?", "hint")]
    }

    private static func leftPad(_ s: String, _ width: Int) -> String {
        String(repeating: " ", count: max(0, width - s.count)) + s
    }
}
