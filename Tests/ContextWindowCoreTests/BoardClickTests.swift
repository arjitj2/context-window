import Testing
@testable import ContextWindowCore

@Test func firstClickOnADimmedBoardOnlyTakesTheKeyboard() {
    // A cell under the "Space to play" dim: focusing must not open, flag or move anything.
    #expect(BoardClickPolicy.outcome(panelHasKeyboard: false, inGameArea: true, hitsTarget: true) == .takeKeyboard)
    // Anywhere on the dimmed board, not only on a cell, takes the keyboard.
    #expect(BoardClickPolicy.outcome(panelHasKeyboard: false, inGameArea: true, hitsTarget: false) == .takeKeyboard)
}

@Test func clicksWithTheKeyboardActOnTheBoard() {
    #expect(BoardClickPolicy.outcome(panelHasKeyboard: true, inGameArea: true, hitsTarget: true) == .act)
    // Empty space inside the game area still drags the panel once you're playing.
    #expect(BoardClickPolicy.outcome(panelHasKeyboard: true, inGameArea: true, hitsTarget: false) == .drag)
}

@Test func clicksOutsideTheGameAreaDragThePanel() {
    #expect(BoardClickPolicy.outcome(panelHasKeyboard: false, inGameArea: false, hitsTarget: false) == .drag)
    #expect(BoardClickPolicy.outcome(panelHasKeyboard: true, inGameArea: false, hitsTarget: false) == .drag)
}
