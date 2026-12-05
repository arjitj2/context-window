/// Something the player did on the Minesweeper board or picker.
public enum MinesweeperInput: Equatable, Sendable {
    case move(dRow: Int, dCol: Int)
    /// Open the cursor's cell, or chord on it.
    case open
    /// Toggle a flag on the cursor's cell.
    case flag
    case digit(Int)
    case abandon
    /// A click: open (or chord on) that cell.
    case click(cell: Int)
    /// A right-click or ⌃-click: toggle a flag on that cell.
    case flagCell(Int)
}

/// Maps key presses to Minesweeper inputs by key code: `x` and `z` by their
/// position (side by side on the bottom row), digits on the top row or keypad.
/// Space, Tab, `[`, `]`, ↩ and Esc are panel keys and never reach the board.
public enum MinesweeperKeys {
    private static let digitCodes: [UInt16: Int] = [
        18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9,
        83: 1, 84: 2, 85: 3, 86: 4, 87: 5, 88: 6, 89: 7, 91: 8, 92: 9,
    ]

    public static func input(keyCode: UInt16, command: Bool, shift: Bool) -> MinesweeperInput? {
        if command { return keyCode == 45 && !shift ? .abandon : nil }   // ⌘N
        if let digit = digitCodes[keyCode] { return shift ? nil : .digit(digit) }
        switch keyCode {
        case 7: return .open                       // x
        case 6: return .flag                       // z
        case 123: return .move(dRow: 0, dCol: -1)
        case 124: return .move(dRow: 0, dCol: 1)
        case 125: return .move(dRow: 1, dCol: 0)
        case 126: return .move(dRow: -1, dCol: 0)
        default: return nil
        }
    }
}
