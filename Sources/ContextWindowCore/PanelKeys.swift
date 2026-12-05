/// What a key does in the panel once it has the keyboard.
public enum PanelAction: Equatable, Sendable {
    case play, nextGame, previousGame, pickUp, pickDown, go, back
}

/// The panel's key map. Brackets match by the typed character, so they work on any
/// keyboard layout; every other key matches by its key code. In game mode the arrows
/// map to nothing: they're kept free for games that use them.
public enum PanelKeys {
    /// `characters` is `NSEvent.characters` (not `charactersIgnoringModifiers`: on layouts
    /// such as German, `[` is typed with ⌥, and ignoring modifiers would give "5").
    public static func action(keyCode: UInt16, characters: String?, shift: Bool, mode: PanelMode) -> PanelAction? {
        switch characters {
        case "[": return .pickUp
        case "]": return .pickDown
        default: break
        }
        switch keyCode {
        case 36, 76: return .go          // Return, keypad Enter
        case 53: return .back            // Esc
        default: break
        }
        switch mode {
        case .game:
            switch keyCode {
            case 49: return .play                              // Space
            case 48: return shift ? .previousGame : .nextGame  // Tab, ⇧Tab
            default: return nil
            }
        case .glance:
            switch keyCode {
            case 126: return .pickUp     // ↑
            case 125: return .pickDown   // ↓
            default: return nil
            }
        }
    }
}
