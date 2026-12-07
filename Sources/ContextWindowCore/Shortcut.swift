import Foundation

/// The global shortcut (⌃⌥Space by default): a virtual key code and modifier names (control, option, shift,
/// command), as config.json stores them. Settings ▸ Keyboard Shortcut… records a new one.
public struct Shortcut: Equatable, Sendable {
    public var keyCode: UInt32
    /// Lowercased names in a fixed order: control, option, shift, command.
    public var modifiers: [String]

    public static let standard = Shortcut(keyCode: 49, modifiers: ["control", "option"])
    static let order = ["control", "option", "shift", "command"]
    static let symbols = ["control": "⌃", "option": "⌥", "shift": "⇧", "command": "⌘"]

    public init(keyCode: UInt32, modifiers: [String]) {
        self.keyCode = keyCode
        let names = Set(modifiers.map { $0.lowercased() })
        self.modifiers = Self.order.filter(names.contains)
    }

    public init(config: Config) {
        self.init(keyCode: config.hotKeyCode, modifiers: config.hotKeyModifiers)
    }

    /// "⌃⌥Space", "⌘⇧K", "⌥F5".
    public var label: String {
        modifierSymbols + Self.keyName(keyCode)
    }

    /// "⌃⌥".
    public var modifierSymbols: String {
        modifiers.compactMap { Self.symbols[$0] }.joined()
    }

    // MARK: Recording

    public enum Problem: Equatable, Sendable {
        /// Needs ⌃, ⌥ or ⌘: with no modifier, or only ⇧, it would take over ordinary typing everywhere.
        case needsModifier
        /// A modifier key on its own isn't a shortcut.
        case modifierOnly
        /// Esc cancels recording.
        case escape
    }

    /// Why a key press can't be the shortcut; nil when it can.
    public static func problem(keyCode: UInt32, modifiers: [String]) -> Problem? {
        if keyCode == 53 { return .escape }
        if modifierKeyCodes.contains(keyCode) { return .modifierOnly }
        let names = Set(modifiers.map { $0.lowercased() })
        if names.isDisjoint(with: ["control", "option", "command"]) { return .needsModifier }
        return nil
    }

    public static func message(_ problem: Problem) -> String {
        switch problem {
        case .needsModifier: "Include ⌃, ⌥ or ⌘, so it doesn't get in the way of typing."
        case .modifierOnly: "Hold the modifiers and press a key."
        case .escape: "Esc cancels. Pick another key."
        }
    }

    // MARK: Key names

    static let modifierKeyCodes: Set<UInt32> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]

    /// The key's name on a US keyboard; letters and digits as printed on the key.
    public static func keyName(_ keyCode: UInt32) -> String {
        if let name = named[keyCode] { return name }
        if let character = ansi[keyCode] { return character }
        return "Key \(keyCode)"
    }

    static let named: [UInt32: String] = [
        49: "Space", 36: "Return", 48: "Tab", 51: "Delete", 117: "⌦", 53: "Esc",
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9",
        109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17",
        79: "F18", 80: "F19", 90: "F20", 76: "Enter",
    ]

    static let ansi: [UInt32: String] = [
        0: "A", 11: "B", 8: "C", 2: "D", 14: "E", 3: "F", 5: "G", 4: "H", 34: "I", 38: "J", 40: "K", 37: "L",
        46: "M", 45: "N", 31: "O", 35: "P", 12: "Q", 15: "R", 1: "S", 17: "T", 32: "U", 9: "V", 13: "W",
        7: "X", 16: "Y", 6: "Z",
        29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9",
        27: "-", 24: "=", 33: "[", 30: "]", 42: "\\", 41: ";", 39: "'", 43: ",", 47: ".", 44: "/", 50: "`",
    ]
}
