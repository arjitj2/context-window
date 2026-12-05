import Foundation
import Testing
@testable import ContextWindowCore

/// Local-only: replays real probe snapshots if CW_PROBE_DIR is set (never committed data). Skipped otherwise.
@Test func replayRealProbe() throws {
    guard let dir = ProcessInfo.processInfo.environment["CW_PROBE_DIR"] else { return }
    let files = try FileManager.default.contentsOfDirectory(atPath: dir).filter { $0.hasPrefix("snap-") }.sorted()
    let tracker = ClaudeUITracker()
    for (i, name) in files.enumerated() {
        let text = try String(contentsOfFile: dir + "/" + name, encoding: .utf8)
        let focused = text.split(separator: "\n").first?.components(separatedBy: "focused=").last?.split(separator: " ").first.map(String.init)
        let state = ClaudeUIParser.parse(UINode.parseProbeText(text))
        let events = tracker.update(state, focusedSession: focused == "-" ? nil : focused, now: Date(timeIntervalSince1970: Double(i) * 1.5))
        let running = state.threads.filter { $0.status == .running }.map(\.title)
        print(String(format: "%02d", i), "open=\(state.openTitle ?? "-") stop=\(state.openStopVisible) stream=\(state.openStreaming) step=\(state.openStepRunning) running=\(running)",
              events.map { "\($0.event.signal)@\($0.event.conversation.id.suffix(6))" })
    }
}
