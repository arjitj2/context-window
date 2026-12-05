import Foundation
import Testing
@testable import ContextWindowCore

private let a = ConversationID(agent: .claude, id: "local_a")
private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 4_000_000 + s) }
private func q(_ events: [(AgentSignal, Double)]) -> ConversationQueue {
    var queue = ConversationQueue()
    for (s, at) in events { queue.apply(AgentEvent(conversation: a, signal: s, at: t(at))) }
    return queue
}
private func shows(_ queue: ConversationQueue, at s: Double) -> Bool {
    var p = PopupPolicy(popupDelay: 4)
    return p.update(now: t(s), queue: queue, isPlaying: false, paused: false)
}

// Queue bookkeeping

@Test func toolUseRecordsLatestToolTime() {
    let queue = q([(.working, 0), (.toolUse, 6), (.toolUse, 9)])
    #expect(queue.conversations[a]?.lastToolAt == t(9))
    #expect(queue.conversations[a]?.state == .working)
}

@Test func newPromptClearsToolAndOutputTimes() {
    let queue = q([(.working, 0), (.toolUse, 6), (.output, 7), (.done, 20), (.working, 30)])
    #expect(queue.conversations[a]?.lastToolAt == nil)
    #expect(queue.conversations[a]?.lastOutputAt == nil)
}

@Test func toolUseResumesNeedsYou() {
    #expect(q([(.working, 0), (.needsYou, 5), (.toolUse, 8)]).conversations[a]?.state == .working)
}

@Test func toolUseOnDoneIsIgnored() {
    #expect(q([(.done, 0), (.toolUse, 1)]).conversations[a]?.state == .done)
}

// Parsers emit the tool signal

@Test func claudeToolHooksAreToolUse() {
    func kind(_ name: String) -> ClaudeHookEvent.Kind? {
        ClaudeHookEvent.parse(line: #"{"agent":"claude","receivedAt":1,"payload":{"hook_event_name":"\#(name)","session_id":"s"}}"#)?.kind
    }
    #expect(kind("PreToolUse") == .toolUse)
    #expect(kind("PostToolUse") == .toolUse)
}

@Test func codexToolCallsAreToolUse() {
    for type in ["function_call", "custom_tool_call"] {
        let line = #"{"timestamp":"2026-11-30T12:00:01.000Z","type":"response_item","payload":{"type":"\#(type)","name":"shell"}}"#
        #expect(CodexLogParser.signal(fromLine: line)?.0 == .toolUse)
    }
}

@Test func connectInstallsPreToolUse() throws {
    let out = try ClaudeHookInstaller.install(into: nil, hookBinary: URL(fileURLWithPath: "/x/cw-hook"))
    let hooks = (try JSONSerialization.jsonObject(with: out) as? [String: Any])?["hooks"] as? [String: Any]
    #expect(hooks?["PreToolUse"] != nil)
}
