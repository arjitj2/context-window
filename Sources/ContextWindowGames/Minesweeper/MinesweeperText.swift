import Foundation

/// Every string Minesweeper shows: header, picker rows, keys line, prompts.
public enum MinesweeperText {
    public static let title = "Minesweeper"
    public static let abandonPrompt = "Abandon this board? ⌘N again to confirm"
    public static let nextBoard = "Next board?"
    /// Heads the picker card laid over the board after a mine.
    public static let boom = "Boom."

    /// `7 mines · 1:23` while a board is up; `12 cleared` on the picker.
    public static func headerRight(_ session: MinesweeperSession, totalWon: Int) -> String {
        guard let board = session.board else { return "\(totalWon) cleared" }
        let left = board.minesLeft
        return "\(left) \(abs(left) == 1 ? "mine" : "mines") · \(SudokuText.elapsed(board.elapsed))"
    }

    /// `✓ Cleared in 1:23 · medium · best 1:10`.
    public static func wonLine(_ win: MinesweeperWin, best: TimeInterval?) -> String {
        var line = "✓ Cleared in \(SudokuText.elapsed(win.time)) · \(win.level.rawValue)"
        if let best { line += " · best \(SudokuText.elapsed(best))" }
        return line
    }

    /// `1  easy      3/5 won · best  0:42`, `3  hard      0/0 won`, or `2  medium    making…`.
    public static func pickerRow(_ level: MinesweeperLevel, stats: MinesweeperStats, ready: Bool) -> String {
        let name = level.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0)
        let head = "\(level.number)  \(name)"
        guard ready else { return head + " making…" }
        var row = head + leftPad("\(stats.won)/\(stats.played)", 5) + " won"
        if let best = stats.best { row += " · best " + leftPad(SudokuText.elapsed(best), 5) }
        return row
    }

    /// The keys line: the picker's keys (also after a mine, when the picker is laid over the board)
    /// or the board's keys.
    public static func keyHints(_ session: MinesweeperSession) -> [KeyHint] {
        switch session.screen {
        case .lost, .picker: [KeyHint("1-3", "start a board")]
        case .playing, .confirmingAbandon: [KeyHint("↑↓←→", "move"), KeyHint("x", "open"), KeyHint("z", "flag")]
        }
    }

    private static func leftPad(_ s: String, _ width: Int) -> String {
        String(repeating: " ", count: max(0, width - s.count)) + s
    }
}
