import Foundation
import Testing
@testable import ContextWindowCore

private let bin = URL(fileURLWithPath: "/Users/me/Library/Application Support/ContextWindow/bin/cw-hook")

private func object(_ data: Data) -> [String: Any] {
    try! JSONSerialization.jsonObject(with: data) as! [String: Any]
}
private func entries(_ data: Data, _ event: String) -> [[String: Any]] {
    (object(data)["hooks"] as? [String: Any])?[event] as? [[String: Any]] ?? []
}
private func commands(_ data: Data, _ event: String) -> [String] {
    entries(data, event).flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
}

private let otherTool = Data(#"""
{"model":"x","hooks":{"Stop":[{"matcher":"","hooks":[{"type":"command","command":"other-tool-hook stop"}]}]}}
"""#.utf8)

@Test func installIntoNilCreatesAllFourHooks() throws {
    let out = try ClaudeHookInstaller.install(into: nil, hookBinary: bin)
    for event in ["UserPromptSubmit", "Notification", "Stop", "PostToolUse"] {
        #expect(commands(out, event) == [#""/Users/me/Library/Application Support/ContextWindow/bin/cw-hook" claude"#])
    }
    let hook = (entries(out, "Stop").first?["hooks"] as? [[String: Any]])?.first
    #expect(hook?["type"] as? String == "command")
    #expect(hook?["timeout"] as? Int == 5)
    #expect(try ClaudeHookInstaller.install(into: Data(), hookBinary: bin) == out)
}

@Test func installIsIdempotent() throws {
    let once = try ClaudeHookInstaller.install(into: nil, hookBinary: bin)
    let twice = try ClaudeHookInstaller.install(into: once, hookBinary: bin)
    #expect(commands(twice, "Stop").count == 1)
    #expect(once == twice)
}

@Test func installPreservesOtherHooksAndKeys() throws {
    let out = try ClaudeHookInstaller.install(into: otherTool, hookBinary: bin)
    #expect(object(out)["model"] as? String == "x")
    #expect(commands(out, "Stop").count == 2)
    #expect(commands(out, "Stop").contains("other-tool-hook stop"))
}

@Test func malformedThrows() {
    #expect(throws: ClaudeHookInstaller.Failure.malformedSettings) {
        try ClaudeHookInstaller.install(into: Data("{".utf8), hookBinary: bin)
    }
    #expect(throws: ClaudeHookInstaller.Failure.malformedSettings) {
        try ClaudeHookInstaller.install(into: Data(#"{"hooks":[1,2]}"#.utf8), hookBinary: bin)
    }
}

@Test func uninstallRemovesOnlyOursAndEmptyArrays() throws {
    let installed = try ClaudeHookInstaller.install(into: otherTool, hookBinary: bin)
    let out = try ClaudeHookInstaller.uninstall(from: installed)
    #expect(commands(out, "Stop") == ["other-tool-hook stop"])
    let hooks = object(out)["hooks"] as? [String: Any]
    #expect(hooks?["UserPromptSubmit"] == nil)
    #expect(object(out)["model"] as? String == "x")
}

@Test func isInstalledReflectsState() throws {
    #expect(!ClaudeHookInstaller.isInstalled(nil))
    #expect(!ClaudeHookInstaller.isInstalled(otherTool))
    let installed = try ClaudeHookInstaller.install(into: otherTool, hookBinary: bin)
    #expect(ClaudeHookInstaller.isInstalled(installed))
    #expect(!ClaudeHookInstaller.isInstalled(try ClaudeHookInstaller.uninstall(from: installed)))
}
