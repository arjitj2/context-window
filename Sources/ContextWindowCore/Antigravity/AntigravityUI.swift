import Foundation

/// What Antigravity's window shows: its sidebar's conversation rows, which row is open, and whether the open
/// conversation is waiting for your answer. Antigravity exposes its page to Accessibility without any flag.
public struct AntigravityUIState: Equatable, Sendable {
    public enum RowStatus: Equatable, Sendable {
        /// Shows how long ago it last ran ("now", "8m", "2d").
        case idle
        /// Shows the unread dot: a turn finished that you haven't looked at.
        case unread
        /// Shows neither: a spinner while working, or a bell while asking you something (both hidden from
        /// Accessibility, so they can't be told apart here).
        case busy
    }

    public struct Row: Equatable, Sendable {
        public let id: String
        public let title: String
        public let status: RowStatus
        public init(id: String, title: String, status: RowStatus) {
            self.id = id
            self.title = title
            self.status = status
        }
    }

    public var rows: [Row] = []
    /// The open conversation: the highlighted row's, else the one in the page's address (shown even when
    /// Antigravity's sidebar leaves it out). nil when neither shows one.
    public var openID: String?
    /// The open conversation shows "Waiting for user input" or a question to answer.
    public var openWaitingForInput = false

    public init() {}
}

/// Reads Antigravity's accessibility tree (undocumented UI; matched on structure, link targets and English labels).
public enum AntigravityUIParser {
    /// A sidebar row is a link to `/c/<conversation id>` inside an `agy-sidebar-row` group.
    static let rowClass = "agy-sidebar-row"
    /// The open row's group has these (an unopened row has `hover:` variants of them only).
    static let openRowClasses: Set<String> = ["bg-background", "ring-1"]

    public static func parse(_ nodes: [UINode]) -> AntigravityUIState {
        var state = AntigravityUIState()
        var seen: Set<String> = []
        for (row, link) in rowLinks(nodes) {
            guard let id = conversationID(nodes[link].url), seen.insert(id).inserted else { continue }
            let title = nodes[link].desc ?? nodes[link].title ?? ""
            state.rows.append(.init(id: id, title: title, status: status(nodes, row: row, title: title)))
            if classes(nodes[row]).isSuperset(of: openRowClasses) { state.openID = id }
        }
        if state.openID == nil {
            state.openID = nodes.lazy.filter { $0.role == "AXWebArea" }.compactMap { conversationID($0.url) }.first
        }
        state.openWaitingForInput = nodes.contains {
            ($0.role == "AXStaticText" && ($0.value ?? "").hasPrefix("Waiting for user input"))
                || ($0.role == "AXButton" && $0.desc == "Cancel questionnaire")
        }
        return state
    }

    /// The index of each conversation row's link, so the app can press it.
    public static func rowLinkIndices(_ nodes: [UINode]) -> [String: Int] {
        var out: [String: Int] = [:]
        for (_, link) in rowLinks(nodes) {
            if let id = conversationID(nodes[link].url), out[id] == nil { out[id] = link }
        }
        return out
    }

    /// The conversation id in a link to Antigravity's own page: `http://127.0.0.1:<port>/c/<id>`.
    static func conversationID(_ url: String?) -> String? {
        guard let url, let range = url.range(of: "/c/") else { return nil }
        let id = url[range.upperBound...].prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        return id.isEmpty ? nil : String(id)
    }

    /// (row group, link) index pairs, in sidebar order.
    private static func rowLinks(_ nodes: [UINode]) -> [(row: Int, link: Int)] {
        nodes.indices.compactMap { i in
            guard classes(nodes[i]).contains(rowClass),
                  let link = nodes.descendants(of: i).firstIndex(where: { $0.role == "AXLink" && conversationID($0.url) != nil })
            else { return nil }
            return (i, link)
        }
    }

    private static func status(_ nodes: [UINode], row: Int, title: String) -> AntigravityUIState.RowStatus {
        let inside = nodes.descendants(of: row)
        if inside.contains(where: { classes($0).isSuperset(of: ["bg-primary", "rounded-full"]) }) { return .unread }
        // The title is a static text too; any other one is the "how long ago" label.
        let texts = inside.filter { $0.role == "AXStaticText" }.compactMap(\.value)
        var rest = texts
        if let i = rest.firstIndex(of: title) { rest.remove(at: i) }
        return rest.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ? .idle : .busy
    }

    private static func classes(_ node: UINode) -> Set<String> {
        Set((node.cls ?? "").split(separator: " ").map(String.init))
    }
}

/// Turns successive Antigravity UI states into events for conversations no hook reports: remote ones (they run
/// in Google's cloud) and local ones while Antigravity isn't connected. A busy row must stay busy for
/// `ClaudeUITracker.confirmDelay` before it counts; it's done once its row shows a time or the unread dot, even
/// after the row was missing from the sidebar for a while.
/// Needs you only when it's the open conversation and that shows a question waiting for your answer.
public final class AntigravityUITracker {
    private struct Track {
        var busySince: Date?
        var confirmed = false
        var waiting = false
    }

    private var tracks: [String: Track] = [:]

    public init() {}

    public func update(_ state: AntigravityUIState, hookedIDs: Set<String>, now: Date) -> [(event: AgentEvent, info: ConversationInfo)] {
        var out: [(event: AgentEvent, info: ConversationInfo)] = []
        func emit(_ row: AntigravityUIState.Row, _ signal: AgentSignal, at: Date) {
            out.append((AgentEvent(conversation: ConversationID(agent: .antigravity, id: row.id), signal: signal, at: at),
                        ConversationInfo(title: row.title)))
        }
        for row in state.rows where !hookedIDs.contains(row.id) {
            var track = tracks[row.id] ?? Track()
            let waiting = row.status == .busy && state.openID == row.id && state.openWaitingForInput
            if row.status == .busy {
                let since = track.busySince ?? now
                track.busySince = since
                if !track.confirmed, waiting || now.timeIntervalSince(since) >= ClaudeUITracker.confirmDelay {
                    track.confirmed = true
                    if !waiting { emit(row, .working, at: since) }
                }
                if track.confirmed, waiting != track.waiting {
                    emit(row, waiting ? .needsYou : .activity, at: now)
                    track.waiting = waiting
                }
            } else {
                if track.confirmed { emit(row, .done, at: now) }
                track = Track()
            }
            tracks[row.id] = track
        }
        // A working conversation missing from the sidebar stays tracked: Antigravity sometimes drops a project's rows
        // for a while, and the conversation is done once its row shows a time again. Others are forgotten.
        let present = Set(state.rows.map(\.id))
        tracks = tracks.filter { (present.contains($0.key) || $0.value.confirmed) && !hookedIDs.contains($0.key) }
        return out
    }
}
