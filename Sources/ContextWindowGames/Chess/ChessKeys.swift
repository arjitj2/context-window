/// Something the player did on the chess board or picker.
public enum ChessInput: Equatable, Sendable {
    /// Cursor movement in screen directions (`dRow` 1 is down).
    case move(dRow: Int, dCol: Int)
    /// `x`: pick up the piece under the cursor, or put the picked-up one down there.
    case pick
    /// A click on a square: picks up the player's piece, or moves the picked-up one there.
    case click(square: Int)
    /// 1–3: start a puzzle of that level (on the picker, after a solve, or mid-puzzle).
    case digit(Int)
    /// Name the piece to move; again, also light up its square and target.
    case hint
    case abandon
}

/// Maps key presses to chess inputs by key code. `?` matches the typed
/// character, like Sudoku's, so it works on any keyboard layout.
public enum ChessKeys {
    private static let digitCodes: [UInt16: Int] = [18: 1, 19: 2, 20: 3, 83: 1, 84: 2, 85: 3]   // top row, keypad
    private static let xCode: UInt16 = 7

    /// `characters` is `NSEvent.characters`, used only to spot `?`.
    public static func input(keyCode: UInt16, characters: String? = nil, command: Bool, shift: Bool) -> ChessInput? {
        if command { return keyCode == 45 && !shift ? .abandon : nil }   // ⌘N
        if characters == "?" { return .hint }
        if shift { return nil }
        if let digit = digitCodes[keyCode] { return .digit(digit) }
        switch keyCode {
        case xCode: return .pick
        case 123: return .move(dRow: 0, dCol: -1)
        case 124: return .move(dRow: 0, dCol: 1)
        case 125: return .move(dRow: 1, dCol: 0)
        case 126: return .move(dRow: -1, dCol: 0)
        default: return nil
        }
    }
}
