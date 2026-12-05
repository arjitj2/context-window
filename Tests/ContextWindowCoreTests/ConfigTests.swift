import Foundation
import Testing
@testable import ContextWindowCore

@Test func configDefaultsWhenMissingOrPartial() {
    let dir = makeTempDir()
    let missing = Config.load(from: dir.appendingPathComponent("none.json"))
    #expect(missing == Config())
    let partialURL = dir.appendingPathComponent("p.json")
    write(#"{"popupDelaySeconds": 2}"#, to: partialURL)
    let partial = Config.load(from: partialURL)
    #expect(partial.popupDelaySeconds == 2)
    #expect(partial.hotKeyCode == 49)
    #expect(partial.hotKeyModifiers == ["control", "option"])
    #expect(partial.corner == .bottomRight)
}

@Test func configInvalidJSONGivesDefaults() {
    let url = makeTempDir().appendingPathComponent("bad.json")
    write("{", to: url)
    #expect(Config.load(from: url) == Config())
}

@Test func pathsAreRootedAtHome() {
    let home = URL(fileURLWithPath: "/tmp/h")
    let p = Paths(home: home)
    #expect(p.eventsFile.path == "/tmp/h/Library/Application Support/ContextWindow/events.jsonl")
    #expect(p.claudeSettings.path == "/tmp/h/.claude/settings.json")
    #expect(p.claudeSessionsDir.path == "/tmp/h/Library/Application Support/Claude/claude-code-sessions")
    #expect(p.codexSessionsDir.path == "/tmp/h/.codex/sessions")
    #expect(p.codexSessionIndex.path == "/tmp/h/.codex/session_index.jsonl")
    #expect(p.hookBinary.path == "/tmp/h/Library/Application Support/ContextWindow/bin/cw-hook")
}
