import Testing
@testable import ContextWindowCore

@Test func gameModeKeys() {
    func a(_ code: UInt16, _ chars: String? = nil, shift: Bool = false) -> PanelAction? {
        PanelKeys.action(keyCode: code, characters: chars, shift: shift, mode: .game)
    }
    #expect(a(49, " ") == .play)
    #expect(a(48, "\t") == .nextGame)
    #expect(a(48, "\t", shift: true) == .previousGame)
    #expect(a(33, "[") == .pickUp)
    #expect(a(30, "]") == .pickDown)
    #expect(a(36, "\r") == .go)
    #expect(a(76, "\u{3}") == .go)
    #expect(a(53, "\u{1b}") == .back)
    for arrow: UInt16 in [123, 124, 125, 126] { #expect(a(arrow) == nil) }   // reserved for puzzles
}

@Test func bracketsMatchByCharacterOnAnyLayout() {
    // A layout where "[" is typed from a different physical key.
    #expect(PanelKeys.action(keyCode: 37, characters: "[", shift: false, mode: .game) == .pickUp)
    #expect(PanelKeys.action(keyCode: 33, characters: "ü", shift: false, mode: .game) == nil)
}

@Test func glanceModeKeys() {
    func a(_ code: UInt16, _ chars: String? = nil) -> PanelAction? {
        PanelKeys.action(keyCode: code, characters: chars, shift: false, mode: .glance)
    }
    #expect(a(33, "[") == .pickUp)
    #expect(a(30, "]") == .pickDown)
    #expect(a(126) == .pickUp)
    #expect(a(125) == .pickDown)
    #expect(a(36, "\r") == .go)
    #expect(a(53, "\u{1b}") == .back)
    #expect(a(49, " ") == nil)
    #expect(a(48, "\t") == nil)
}

/// Sudoku's board keys must reach the game: in game mode the panel takes none of them.
@Test func panelLeavesSudokuKeysToTheGame() {
    let boardKeys: [(UInt16, String)] = [
        (18, "1"), (25, "9"), (83, "1"), (92, "9"), (29, "0"), (82, "0"), (51, "\u{7f}"), (117, "\u{f728}"),
        (18, "!"), (21, "$"), (26, "&"),                                   // ⇧1, ⇧4, ⇧7 (US)
        (123, "\u{f702}"), (124, "\u{f703}"), (125, "\u{f701}"), (126, "\u{f700}"),
        (6, "z"), (45, "n"),                                               // ⌘Z, ⌘N
    ]
    for (code, chars) in boardKeys {
        #expect(PanelKeys.action(keyCode: code, characters: chars, shift: false, mode: .game) == nil)
        #expect(PanelKeys.action(keyCode: code, characters: chars, shift: true, mode: .game) == nil)
    }
    // Tab, [ ], ↩, Esc and Space stay panel keys on Sudoku too.
    #expect(PanelKeys.action(keyCode: 48, characters: "\t", shift: false, mode: .game) == .nextGame)
    #expect(PanelKeys.action(keyCode: 33, characters: "[", shift: false, mode: .game) == .pickUp)
    #expect(PanelKeys.action(keyCode: 36, characters: "\r", shift: false, mode: .game) == .go)
    #expect(PanelKeys.action(keyCode: 53, characters: "\u{1b}", shift: false, mode: .game) == .back)
    #expect(PanelKeys.action(keyCode: 49, characters: " ", shift: false, mode: .game) == .play)
}
