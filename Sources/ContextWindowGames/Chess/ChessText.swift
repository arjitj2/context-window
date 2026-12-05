/// Every string chess shows: header, picker rows, keys line, abandon prompt.
public enum ChessText {
    public static let title = "Chess"
    public static let abandonPrompt = "Abandon this puzzle? ⌘N again to confirm"
    public static let nextPuzzle = "Next puzzle?"
    public static let notIt = "not it, try again"
    public static let keyGap = 2

    /// Where the puzzle stands: "your move: white", "not it, try again" or "solved".
    public static func status(_ session: ChessSession) -> String? {
        switch session.screen {
        case .picker: return nil
        case .confirmingAbandon: return abandonPrompt
        case .solved: return "solved"
        case .playing:
            guard let board = session.board else { return nil }
            if session.feedback == .notIt { return notIt }
            return "your move: \(board.player.rawValue)"
        }
    }

    /// The header's right-hand side, longest first, for the renderer to use the
    /// first that fits: `medium · your move: white · streak 3`, then shorter
    /// forms. On the picker, `17 played`.
    public static func headerRight(_ session: ChessSession, stats: ChessStats, totalPlayed: Int) -> [String] {
        guard let board = session.board, let status = status(session) else { return ["\(totalPlayed) played"] }
        let level = board.puzzle.level.rawValue
        let streak = stats.streak > 0 ? "streak \(stats.streak)" : nil
        let short: String
        switch session.screen {
        case .solved: short = "solved"
        default: short = session.feedback == .notIt ? "not it" : board.player.rawValue
        }
        let variants: [[String?]] = [
            [level, status, streak],
            [level, short, streak],
            [short, streak],
            [short],
        ]
        return variants.map { $0.compactMap { $0 }.joined(separator: " · ") }
    }

    /// `1  easy     12 · 8 first try · streak 3`, `2  medium    0 played`, or `3  hard     loading…`.
    public static func pickerRow(_ level: ChessLevel, stats: ChessStats, ready: Bool) -> String {
        let head = "\(level.number)  " + level.rawValue.padding(toLength: 7, withPad: " ", startingAt: 0)
        guard ready else { return head + "  loading…" }
        guard stats.played > 0 else { return head + leftPad("0", 3) + " played" }
        var row = head + leftPad("\(stats.played)", 3) + " · \(stats.solvedFirstTry) first try"
        if stats.streak > 0 { row += " · streak \(stats.streak)" }
        return row
    }

    /// The keys line: the picker's keys, the board's keys, the solved board's
    /// keys, or, after `?`, the nudge in their place. Two spaces between keys
    /// (`keyGap`) so the board's four fit.
    public static func keyHints(_ session: ChessSession) -> [KeyHint] {
        switch session.screen {
        case .picker: return [KeyHint("1-3", "start a puzzle")]
        case .solved: return [KeyHint("x", "next puzzle"), KeyHint("1-3", "level")]
        case .confirmingAbandon, .playing:
            if let nudge = session.nudge { return [KeyHint("?", nudge)] }
            return [KeyHint("↑↓←→", "move"), KeyHint("x", "pick/place"), KeyHint("?", "hint"), KeyHint("1-3", "level")]
        }
    }

    private static func leftPad(_ s: String, _ width: Int) -> String {
        String(repeating: " ", count: max(0, width - s.count)) + s
    }
}
