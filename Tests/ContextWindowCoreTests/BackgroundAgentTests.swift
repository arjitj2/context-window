import Foundation
import Testing
@testable import ContextWindowCore

private let a = ConversationID(agent: .claude, id: "local_a")
private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 1_000_000 + s) }
private func ev(_ s: AgentSignal, _ at: Double) -> AgentEvent { AgentEvent(conversation: a, signal: s, at: t(at)) }

// MARK: Queue

@Test func aTurnThatEndsWhileABackgroundAgentRunsIsStillWorking() {
    var q = ConversationQueue()
    q.apply(ev(.working, 0))
    q.apply(ev(.backgroundStarted("ag1"), 5))
    q.apply(ev(.done, 8))
    #expect(q.conversations[a]?.state == .working)
    #expect(q.conversations[a]?.since == t(0))  // still the same wait
}

@Test func theMainAgentPicksUpTheFinishedAgentAndItsNextStopIsDone() {
    var q = ConversationQueue()
    q.apply(ev(.working, 0))
    q.apply(ev(.backgroundStarted("ag1"), 5))
    q.apply(ev(.done, 8))
    q.apply(ev(.backgroundFinished("ag1"), 60))
    #expect(q.conversations[a]?.state == .working)  // the main agent is reading its report
    q.apply(ev(.done, 70))
    #expect(q.conversations[a]?.state == .done)
}

@Test func workingUntilEveryBackgroundAgentHasFinished() {
    var q = ConversationQueue()
    q.apply(ev(.working, 0))
    q.apply(ev(.backgroundStarted("ag1"), 1))
    q.apply(ev(.backgroundStarted("ag2"), 2))
    q.apply(ev(.done, 3))
    q.apply(ev(.backgroundFinished("ag1"), 30))
    q.apply(ev(.done, 35))
    #expect(q.conversations[a]?.state == .working)
    q.apply(ev(.backgroundFinished("ag2"), 50))
    q.apply(ev(.done, 55))
    #expect(q.conversations[a]?.state == .done)
}

@Test func aLaunchReadAfterTheStopStillCounts() {
    // The hook's Stop and the transcript's launch line can arrive in either order.
    var q = ConversationQueue()
    q.apply(ev(.working, 0))
    q.apply(ev(.done, 8))
    q.apply(ev(.backgroundStarted("ag1"), 5))
    #expect(q.conversations[a]?.state == .working)
}

@Test func needsYouStillWinsOverABackgroundAgent() {
    var q = ConversationQueue()
    q.apply(ev(.working, 0))
    q.apply(ev(.backgroundStarted("ag1"), 1))
    q.apply(ev(.needsYou, 5))
    #expect(q.conversations[a]?.state == .needsYou)
}

@Test func aBackgroundWaitOutlastsTheQuietTimeoutButNotForever() {
    var q = ConversationQueue()
    q.apply(ev(.working, 0))
    q.apply(ev(.backgroundStarted("ag1"), 1))
    q.apply(ev(.done, 2))
    q.dropStale(now: t(1200), staleAfter: 600) { _ in nil }
    #expect(q.conversations[a]?.state == .working)
    q.dropStale(now: t(1 + ConversationQueue.backgroundStaleAfter + 10), staleAfter: 600) { _ in nil }
    #expect(q.conversations[a] == nil)
}

// MARK: Claude Code transcripts

@Test func readsABackgroundAgentLaunchFromTheTranscript() {
    let line = #"{"type":"user","isSidechain":false,"timestamp":"2026-11-30T07:55:18.262Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_1","content":[]}]},"toolUseResult":{"isAsync":true,"status":"async_launched","agentId":"a555f90c08dee06d2"}}"#
    let item = ClaudeMonitor.background(fromTranscriptLine: line)
    #expect(item?.signal == .backgroundStarted("a555f90c08dee06d2"))
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    #expect(item?.at == formatter.date(from: "2026-11-30T07:55:18.262Z"))
}

@Test func readsABackgroundAgentFinishingFromTheTranscript() {
    let line = #"{"type":"queue-operation","operation":"enqueue","timestamp":"2026-11-30T07:55:49.555Z","sessionId":"s","content":"<task-notification>\n<task-id>a555f90c08dee06d2</task-id>\n<tool-use-id>toolu_1</tool-use-id>\n<status>completed</status>"}"#
    #expect(ClaudeMonitor.background(fromTranscriptLine: line)?.signal == .backgroundFinished("a555f90c08dee06d2"))
}

@Test func otherTranscriptLinesAreNotBackgroundWork() {
    let sync = #"{"type":"user","timestamp":"2026-11-30T07:55:18.262Z","toolUseResult":{"status":"completed","agentId":"x"}}"#
    let removed = #"{"type":"queue-operation","operation":"remove","timestamp":"2026-11-30T07:55:49.555Z","content":"<task-notification>\n<task-id>x</task-id>"}"#
    let sidechain = #"{"type":"user","isSidechain":true,"timestamp":"2026-11-30T07:55:18.262Z","toolUseResult":{"status":"async_launched","agentId":"y"}}"#
    #expect(ClaudeMonitor.background(fromTranscriptLine: sync) == nil)
    #expect(ClaudeMonitor.background(fromTranscriptLine: removed) == nil)
    #expect(ClaudeMonitor.background(fromTranscriptLine: sidechain) == nil)
}

// MARK: Claude cloud threads (the open thread's "… running" step)

private func cloud(_ status: ClaudeUIState.Status, step: Bool) -> ClaudeUIState {
    var s = ClaudeUIState()
    s.threads = [.init(key: "session_B", title: "T", status: status)]
    s.openTitle = "T"
    s.openStepRunning = step
    return s
}
private func signals(_ out: [(event: AgentEvent, info: ConversationInfo)]) -> [AgentSignal] { out.map(\.event.signal) }

@Test func anOpenCloudThreadShowingARunningStepIsWorkingThoughTheSidebarSaysIdle() {
    let tracker = ClaudeUITracker()
    _ = tracker.update(cloud(.running, step: false), focusedSession: "session_B", now: t(0))
    _ = tracker.update(cloud(.running, step: false), focusedSession: "session_B", now: t(1))
    #expect(signals(tracker.update(cloud(.running, step: false), focusedSession: "session_B", now: t(4))).contains(.working))
    // The main turn ends; a background agent keeps a "… running" step on screen.
    #expect(!signals(tracker.update(cloud(.unread, step: true), focusedSession: "session_B", now: t(10))).contains(.done))
    #expect(!signals(tracker.update(cloud(.idle, step: true), focusedSession: "session_B", now: t(30))).contains(.done))
    // The step clears: now it's done.
    #expect(signals(tracker.update(cloud(.idle, step: false), focusedSession: "session_B", now: t(60))).contains(.done))
}

@Test func aRunningStepDoesNotOverrideNeedsInput() {
    let tracker = ClaudeUITracker()
    _ = tracker.update(cloud(.running, step: false), focusedSession: "session_B", now: t(0))
    _ = tracker.update(cloud(.running, step: false), focusedSession: "session_B", now: t(4))
    #expect(signals(tracker.update(cloud(.needsInput, step: true), focusedSession: "session_B", now: t(10))).contains(.needsYou))
}
