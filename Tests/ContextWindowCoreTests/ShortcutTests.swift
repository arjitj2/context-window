import Foundation
import Testing
@testable import ContextWindowCore

@Test func standardShortcutIsControlOptionSpace() {
    #expect(Shortcut.standard.label == "⌃⌥Space")
    #expect(Shortcut(config: Config()) == .standard)
}

@Test func modifiersAreListedInMacOrder() {
    let shortcut = Shortcut(keyCode: 40, modifiers: ["Command", "shift", "control"])
    #expect(shortcut.modifiers == ["control", "shift", "command"])
    #expect(shortcut.label == "⌃⇧⌘K")
}

@Test func keysHaveReadableNames() {
    #expect(Shortcut(keyCode: 96, modifiers: ["option"]).label == "⌥F5")
    #expect(Shortcut(keyCode: 36, modifiers: ["command"]).label == "⌘Return")
    #expect(Shortcut(keyCode: 18, modifiers: ["control"]).label == "⌃1")
    #expect(Shortcut.keyName(200) == "Key 200")
}

@Test func aShortcutNeedsControlOptionOrCommand() {
    #expect(Shortcut.problem(keyCode: 49, modifiers: []) == .needsModifier)
    #expect(Shortcut.problem(keyCode: 49, modifiers: ["shift"]) == .needsModifier)
    #expect(Shortcut.problem(keyCode: 49, modifiers: ["option"]) == nil)
    #expect(Shortcut.problem(keyCode: 0, modifiers: ["command", "shift"]) == nil)
}

@Test func escapeAndBareModifiersCantBeTheShortcut() {
    #expect(Shortcut.problem(keyCode: 53, modifiers: ["control"]) == .escape)
    #expect(Shortcut.problem(keyCode: 59, modifiers: ["control"]) == .modifierOnly)
}

@Test func savingTheShortcutKeepsOtherSettings() throws {
    var data = try Config.setting(.corner, to: "topLeft", in: nil)
    data = try Config.setting(.hotKeyCode, to: 40, in: data)
    data = try Config.setting(.hotKeyModifiers, to: ["command", "shift"], in: data)
    let config = try JSONDecoder().decode(Config.self, from: data)
    #expect(config.corner == .topLeft)
    #expect(Shortcut(config: config) == Shortcut(keyCode: 40, modifiers: ["shift", "command"]))
}
