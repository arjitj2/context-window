/// What a mouse click on a board game (Sudoku, Minesweeper, Chess) does.
public enum BoardClickOutcome: Equatable, Sendable {
    /// Do what the board says for that spot (open, flag, move, pick a level), keeping the keyboard.
    case act
    /// Only take the keyboard: the click that brings the panel in never plays a move.
    case takeKeyboard
    /// Not a board click: the mouse drags the panel.
    case drag
}

public enum BoardClickPolicy {
    /// `inGameArea`: the click is inside the board's drawing area. `hitsTarget`: it lands on something the
    /// board acts on (a cell, a square, a picker row).
    public static func outcome(panelHasKeyboard: Bool, inGameArea: Bool, hitsTarget: Bool) -> BoardClickOutcome {
        guard inGameArea else { return .drag }
        guard panelHasKeyboard else { return .takeKeyboard }
        return hitsTarget ? .act : .drag
    }
}
