/// Something the player did on the Sudoku board or picker.
public enum SudokuInput: Equatable, Sendable {
    case move(dRow: Int, dCol: Int)
    case digit(Int)
    case mark(Int)
    case clear
    case undo
    case redo
    /// Show a nudge toward the next step; again, also light up where to look.
    case hint
    case abandon
    case click(cell: Int)
}

/// Maps key presses to Sudoku inputs by key code, so ⇧ doesn't turn
/// digits into symbols and the keypad works too. `?` is the exception: it
/// matches the typed character, like the panel's `[` and `]`, so it works
/// on any keyboard layout.
public enum SudokuKeys {
    private static let digitCodes: [UInt16: Int] = [
        18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9,        // top row
        83: 1, 84: 2, 85: 3, 86: 4, 87: 5, 88: 6, 89: 7, 91: 8, 92: 9,        // keypad
    ]
    private static let clearCodes: Set<UInt16> = [29, 82, 51, 117]  // 0, keypad 0, Delete, Forward Delete

    /// `characters` is `NSEvent.characters`, used only to spot `?`.
    public static func input(keyCode: UInt16, characters: String? = nil, command: Bool, shift: Bool) -> SudokuInput? {
        if command {
            switch keyCode {
            case 6: return shift ? .redo : .undo      // Z
            case 45: return shift ? nil : .abandon    // N
            default: return nil
            }
        }
        if let digit = digitCodes[keyCode] { return shift ? .mark(digit) : .digit(digit) }
        if clearCodes.contains(keyCode) { return .clear }
        if characters == "?" { return .hint }
        switch keyCode {
        case 123: return .move(dRow: 0, dCol: -1)
        case 124: return .move(dRow: 0, dCol: 1)
        case 125: return .move(dRow: 1, dCol: 0)
        case 126: return .move(dRow: -1, dCol: 0)
        default: return nil
        }
    }
}
