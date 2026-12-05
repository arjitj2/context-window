import Foundation

/// A game played on a board with the keyboard and mouse (Sudoku, Minesweeper, Chess),
/// as opposed to the one-button arcade games. The panel gives a board game
/// every key that isn't a panel key, keeps its timer running only while it has
/// the keyboard, and saves it when it's left.
public protocol BoardGame: AnyObject {
    static var title: String { get }
    /// A key that isn't a panel key. Returns true if the board used it.
    @discardableResult
    func key(keyCode: UInt16, characters: String?, command: Bool, shift: Bool, now: Date) -> Bool
    /// Whether ⌘ + this key is one of the board's (it can arrive as a key equivalent instead of a key).
    func usesCommandKey(keyCode: UInt16, shift: Bool) -> Bool
    /// A panel key (Tab, [ ], ↩, Esc, Space) while the board is up.
    func panelKey(now: Date)
    /// The panel took the keyboard with the board up (or the board came up while it had it).
    func noteActivity(now: Date)
    /// One display tick while the board is on screen and the panel has the keyboard.
    func tick(_ seconds: TimeInterval, now: Date)
    /// The board stops being played: the panel lost the keyboard, or another game came up.
    func leave(now: Date)
    /// Writes everything now (on quit).
    func save(now: Date)
    /// The keys line under the board, and the spaces between its hints.
    var keyHints: [KeyHint] { get }
    var keyGap: Int { get }
}

extension SudokuGame: BoardGame {
    public static var title: String { SudokuText.title }
    public func usesCommandKey(keyCode: UInt16, shift: Bool) -> Bool {
        SudokuKeys.input(keyCode: keyCode, command: true, shift: shift) != nil
    }
    public var keyHints: [KeyHint] { SudokuText.keyHints(session) }
    public var keyGap: Int { SudokuText.keyGap }
}

extension MinesweeperGame: BoardGame {
    public static var title: String { MinesweeperText.title }
    public func usesCommandKey(keyCode: UInt16, shift: Bool) -> Bool {
        MinesweeperKeys.input(keyCode: keyCode, command: true, shift: shift) != nil
    }
    public var keyHints: [KeyHint] { MinesweeperText.keyHints(session) }
    public var keyGap: Int { 3 }
}

extension ChessGame: BoardGame {
    public static var title: String { ChessText.title }
    public func usesCommandKey(keyCode: UInt16, shift: Bool) -> Bool {
        ChessKeys.input(keyCode: keyCode, command: true, shift: shift) != nil
    }
    public var keyHints: [KeyHint] { ChessText.keyHints(session) }
    public var keyGap: Int { ChessText.keyGap }
}
