import Foundation
import Testing
@testable import ContextWindowCore

private let transcript = "/Users/me/.gemini/antigravity/brain/c1/.system_generated/logs/transcript.jsonl"

private func line(_ payload: [String: Any], agent: String = "antigravity", at: Double = 10) -> String {
    let data = try! JSONSerialization.data(withJSONObject: ["agent": agent, "receivedAt": at, "payload": payload])
    return String(decoding: data, as: UTF8.self)
}

private func payload(_ event: String, _ extra: [String: Any] = [:]) -> [String: Any] {
    ["hookEventName": event, "conversationId": "c1", "transcriptPath": transcript, "cwd": "/repo"].merging(extra) { $1 }
}

@Test func antigravityPreInvocationZeroStartsATurn() throws {
    // protojson leaves a 0 invocationNum out.
    let start = try #require(AntigravityHookEvent.parse(line: line(payload("PreInvocation"))))
    #expect(start.kind == .turnStarted)
    #expect(start.conversationID == "c1" && start.cwd == "/repo" && start.at == Date(timeIntervalSince1970: 10))
    #expect(AntigravityHookEvent.parse(line: line(payload("PreInvocation", ["invocationNum": 0])))?.kind == .turnStarted)
    #expect(AntigravityHookEvent.parse(line: line(payload("PreInvocation", ["invocationNum": 3])))?.kind == .modelCall)
}

@Test func antigravityToolAndStopKinds() {
    #expect(AntigravityHookEvent.parse(line: line(payload("PostToolUse")))?.kind == .toolUse)
    #expect(AntigravityHookEvent.parse(line: line(payload("Stop")))?.kind == .stopped(backgroundRunning: false))
    #expect(AntigravityHookEvent.parse(line: line(payload("Stop", ["fullyIdle": true])))?.kind == .stopped(backgroundRunning: false))
    #expect(AntigravityHookEvent.parse(line: line(payload("Stop", ["fullyIdle": false])))?.kind == .stopped(backgroundRunning: true))
}

@Test func antigravityIgnoresOtherAgentsAndEvents() {
    #expect(AntigravityHookEvent.parse(line: line(payload("Stop"), agent: "claude")) == nil)
    #expect(AntigravityHookEvent.parse(line: line(payload("PreToolUse"))) == nil)
    #expect(AntigravityHookEvent.parse(line: line(payload("Stop", ["conversationId": ""]))) == nil)
    #expect(AntigravityHookEvent.parse(line: "not json") == nil)
    // And Claude's parser leaves Antigravity lines alone.
    #expect(ClaudeHookEvent.parse(line: line(payload("Stop", ["hook_event_name": "Stop", "session_id": "s"]))) == nil)
}

@Test func antigravityDesktopAppOnly() {
    let desktop = AntigravityHookEvent.parse(line: line(payload("Stop")))
    let cli = AntigravityHookEvent.parse(line: line(payload("Stop", ["transcriptPath": "/Users/me/.gemini/antigravity-cli/brain/c1/t.jsonl"])))
    let none = AntigravityHookEvent.parse(line: line(payload("Stop", ["transcriptPath": NSNull()])))
    #expect(desktop?.isDesktopApp == true)
    #expect(cli?.isDesktopApp == false)
    #expect(none?.isDesktopApp == false)
}

@Test func hookRecordKeepsAntigravityFieldsButNeverThePrompt() throws {
    let raw = payload("Stop", ["lastUserInput": "secret prompt", "modelName": "m", "fullyIdle": false,
                               "terminationReason": "NO_TOOL_CALL", "workspacePaths": ["/repo"]])
    let data = try #require(HookRecord.line(agent: "antigravity", payload: raw, now: Date(timeIntervalSince1970: 7)))
    let text = String(decoding: data, as: UTF8.self)
    #expect(text.hasSuffix("\n"))
    #expect(!text.contains("secret prompt") && !text.contains("modelName") && !text.contains("workspacePaths"))
    let event = try #require(AntigravityHookEvent.parse(line: String(text.dropLast())))
    #expect(event.kind == .stopped(backgroundRunning: true))
    #expect(event.transcriptPath == transcript)
    #expect(event.at == Date(timeIntervalSince1970: 7))
}

@Test func hookReplyIsEmptyJSONOnlyForAntigravity() throws {
    let reply = try #require(HookRecord.reply(agent: "antigravity"))
    #expect((try JSONSerialization.jsonObject(with: reply) as? [String: Any])?.isEmpty == true)
    #expect(HookRecord.reply(agent: "claude") == nil)
}

// MARK: Installer

private let bin = URL(fileURLWithPath: "/Users/me/Library/Application Support/ContextWindow/bin/cw-hook")
private let ours = #""/Users/me/Library/Application Support/ContextWindow/bin/cw-hook" antigravity"#

private func root(_ data: Data) -> [String: Any] {
    try! JSONSerialization.jsonObject(with: data) as! [String: Any]
}
private func handlers(_ data: Data, _ name: String, _ event: String) -> [[String: Any]] {
    let list = (root(data)[name] as? [String: Any])?[event] as? [[String: Any]] ?? []
    return list.flatMap { ($0["hooks"] as? [[String: Any]]) ?? [$0] }
}

private let otherHooks = Data(#"""
{"lint": {"PostToolUse": [{"matcher": "*", "hooks": [{"type": "command", "command": "./lint.sh"}]}]}}
"""#.utf8)

@Test func antigravityInstallAddsOneEntryAndNoPreToolUse() throws {
    let out = try AntigravityHookInstaller.install(into: nil, hookBinary: bin)
    let entry = try #require(root(out)["context-window"] as? [String: Any])
    #expect(Set(entry.keys) == ["PreInvocation", "PostToolUse", "Stop"])
    for event in ["PreInvocation", "Stop"] {
        let flat = try #require(entry[event] as? [[String: Any]])
        #expect(flat.count == 1 && flat[0]["command"] as? String == ours && flat[0]["timeout"] as? Int == 5)
        #expect(flat[0]["type"] as? String == "command")
    }
    let grouped = try #require((entry["PostToolUse"] as? [[String: Any]])?.first)
    #expect(grouped["matcher"] as? String == "*")
    #expect(handlers(out, "context-window", "PostToolUse").map { $0["command"] as? String } == [ours])
    #expect(AntigravityHookInstaller.isInstalled(out))
    #expect(try AntigravityHookInstaller.install(into: Data(), hookBinary: bin) == out)
}

@Test func antigravityInstallIsIdempotentAndKeepsOtherHooks() throws {
    let once = try AntigravityHookInstaller.install(into: otherHooks, hookBinary: bin)
    #expect(try AntigravityHookInstaller.install(into: once, hookBinary: bin) == once)
    #expect(handlers(once, "lint", "PostToolUse").map { $0["command"] as? String } == ["./lint.sh"])
    let back = try AntigravityHookInstaller.uninstall(from: once)
    #expect(root(back)["context-window"] == nil)
    #expect(handlers(back, "lint", "PostToolUse").count == 1)
    #expect(!AntigravityHookInstaller.isInstalled(back))
}

@Test func antigravityDisabledOrPartialEntryIsNotInstalled() throws {
    let out = try AntigravityHookInstaller.install(into: nil, hookBinary: bin)
    var object = root(out)
    var entry = object["context-window"] as! [String: Any]
    entry["enabled"] = false
    object["context-window"] = entry
    #expect(!AntigravityHookInstaller.isInstalled(try JSONSerialization.data(withJSONObject: object)))
    entry["enabled"] = nil
    entry["Stop"] = nil
    object["context-window"] = entry
    #expect(!AntigravityHookInstaller.isInstalled(try JSONSerialization.data(withJSONObject: object)))
    #expect(!AntigravityHookInstaller.isInstalled(nil))
    #expect(!AntigravityHookInstaller.isInstalled(otherHooks))
}

@Test func antigravityMalformedHooksFileThrows() {
    #expect(throws: ClaudeHookInstaller.Failure.malformedSettings) {
        try AntigravityHookInstaller.install(into: Data("{".utf8), hookBinary: bin)
    }
    #expect(throws: ClaudeHookInstaller.Failure.malformedSettings) {
        try AntigravityHookInstaller.install(into: Data("[1]".utf8), hookBinary: bin)
    }
}

@Test func hookSetupPointsAtEachFile() {
    let paths = Paths(home: URL(fileURLWithPath: "/Users/me"))
    #expect(HookSetup.claudeCode.file(in: paths).path == "/Users/me/.claude/settings.json")
    #expect(HookSetup.antigravity.file(in: paths).path == "/Users/me/.gemini/config/hooks.json")
    #expect(HookSetup.antigravity.displayPath == "~/.gemini/config/hooks.json")
    #expect(HookSetup.antigravity.intro.contains("never allow, block or change"))
}

@Test func hookSetupConnectedReadsTheFile() throws {
    let paths = Paths(home: makeTempDir())
    #expect(!HookSetup.antigravity.isConnected(paths: paths))
    let data = try HookSetup.antigravity.install(into: nil, hookBinary: bin)
    write(String(decoding: data, as: UTF8.self), to: paths.antigravityHooks)
    #expect(HookSetup.antigravity.isConnected(paths: paths))
    #expect(!HookSetup.claudeCode.isConnected(paths: paths))
}
