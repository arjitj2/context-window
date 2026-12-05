import Foundation

/// What the Codex app shows: sidebar threads with a "Working" status, the open thread (window title)
/// and its Stop button. Codex exposes no thread ids in its UI, so threads are known by title.
public struct CodexUIState: Equatable, Sendable {
    public struct Thread: Equatable, Sendable {
        public let title: String
        public let working: Bool
        public init(title: String, working: Bool) {
            self.title = title
            self.working = working
        }
    }

    public var threads: [Thread] = []
    public var openTitle: String?
    public var openStopVisible = false

    public init() {}
}

/// Reads the Codex app's accessibility tree (undocumented UI; matched on structure and English labels).
public enum CodexUIParser {
    static let defaultWindowTitles: Set<String> = ["ChatGPT", "Codex"]

    /// A sidebar row: an application group with a title that contains a button with the same title.
    private static func rows(_ nodes: [UINode]) -> [(index: Int, title: String)] {
        nodes.indices.compactMap { i in
            let node = nodes[i]
            guard node.role == "AXGroup", node.subrole == "AXApplicationGroup", let title = node.title, !title.isEmpty,
                  nodes.descendants(of: i).contains(where: { $0.role == "AXButton" && $0.title == title })
            else { return nil }
            return (i, title)
        }
    }

    public static func parse(_ nodes: [UINode]) -> CodexUIState {
        var state = CodexUIState()
        var order: [String] = []
        var working: [String: Bool] = [:]
        for (i, title) in rows(nodes) {
            let isWorking = nodes.descendants(of: i).contains { $0.subrole == "AXApplicationStatus" && $0.title == "Working" }
            if working[title] == nil { order.append(title) }
            working[title] = (working[title] ?? false) || isWorking
        }
        state.threads = order.map { .init(title: $0, working: working[$0] ?? false) }
        if let window = nodes.first(where: { $0.role == "AXWindow" }), let title = window.title, !defaultWindowTitles.contains(title) {
            state.openTitle = title
        }
        state.openStopVisible = nodes.contains { $0.role == "AXButton" && $0.title == "Stop" }
        return state
    }

    /// Index of each sidebar row's button (first occurrence), so the app can press it.
    public static func rowButtons(_ nodes: [UINode]) -> [String: Int] {
        var out: [String: Int] = [:]
        for (i, title) in rows(nodes) where out[title] == nil {
            out[title] = nodes.descendants(of: i).firstIndex(where: { $0.role == "AXButton" && $0.title == title }) ?? i
        }
        return out
    }
}

/// Turns successive Codex UI states into events for Codex cloud tasks (threads with no local session log).
/// "Working" must hold for `ClaudeUITracker.confirmDelay`; done needs the same-titled row still present
/// without "Working" (Codex renames threads mid-run, and a vanished title isn't a finish).
public final class CodexUITracker {
    private struct Track {
        var working = false
        var since: Date?
        var confirmed = false
    }

    private var tracks: [String: Track] = [:]

    public init() {}

    public func update(_ state: CodexUIState, localTitles: Set<String>, now: Date) -> [(event: AgentEvent, info: ConversationInfo)] {
        var out: [(event: AgentEvent, info: ConversationInfo)] = []
        let present = Set(state.threads.map(\.title))
        for thread in state.threads where !localTitles.contains(thread.title) {
            var track = tracks[thread.title] ?? Track()
            let id = ConversationID(agent: .codex, id: "title:\(thread.title)")
            if thread.working {
                if !track.working { track.since = now }
                if !track.confirmed, let since = track.since, now.timeIntervalSince(since) >= ClaudeUITracker.confirmDelay {
                    track.confirmed = true
                    out.append((AgentEvent(conversation: id, signal: .working, at: since), ConversationInfo(title: thread.title)))
                }
            } else {
                if track.confirmed {
                    out.append((AgentEvent(conversation: id, signal: .done, at: now), ConversationInfo(title: thread.title)))
                }
                track.confirmed = false
                track.since = nil
            }
            track.working = thread.working
            tracks[thread.title] = track
        }
        tracks = tracks.filter { present.contains($0.key) }  // renamed or removed: drop quietly
        return out
    }
}
