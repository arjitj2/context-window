import Foundation

/// What Claude Desktop shows: every sidebar thread with its status, and signals from the open thread.
public struct ClaudeUIState: Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        case running, unread, needsInput, idle
    }

    public struct Thread: Equatable, Sendable {
        /// The thread's id (`local_…`, `session_…`, `cse_…`) when the sidebar exposes it, else `title:<title>`.
        public let key: String
        public let title: String
        public let status: Status
        /// Another thread started it: its row says "Started by Claude from …".
        public let isSideSession: Bool
        public init(key: String, title: String, status: Status, isSideSession: Bool = false) {
            self.key = key
            self.title = title
            self.status = status
            self.isSideSession = isSideSession
        }
    }

    public var threads: [Thread] = []
    public var openTitle: String?
    /// The open thread shows a Stop button: it's working.
    public var openStopVisible = false
    /// Text is streaming into the open thread: the user is reading.
    public var openStreaming = false
    /// A "… running" step (thinking, a command, a tool) is showing in the open thread: quiet work.
    public var openStepRunning = false

    public init() {}
}

/// Reads Claude Desktop's accessibility tree (undocumented UI; matched on structure and English labels).
public enum ClaudeUIParser {
    // Classes each element must carry, matched as whole names in any order: Claude's updates reorder
    // class lists and add or drop unrelated ones (2026-12-03: the heading gained `box-content` in front).
    /// A sidebar row carries all of one of these: Claude 20.10192's own row class, or the older layout's utilities.
    static let sidebarLinkClasses: [Set<Substring>] = [["sb-row-main"], ["w-full", "shrink-0", "border-none", "text-start"]]
    static let headingClasses: Set<Substring> = ["flex", "items-center", "min-w-[32px]"]
    static let stepClasses: Set<Substring> = ["cds-reset", "inline-flex", "h-[1lh]"]

    /// True when the space-separated class list `cls` contains every class in `required`.
    static func hasClasses(_ cls: String?, _ required: Set<Substring>) -> Bool {
        guard let cls else { return false }
        return required.isSubset(of: cls.split(separator: " "))
    }
    static let idPattern = try! NSRegularExpression(pattern: #"(local_[A-Za-z0-9-]+|session_[A-Za-z0-9]+|cse_[A-Za-z0-9_-]+)$"#)

    /// Sidebar threads with the index of their link node (so the app can press it).
    public static func sidebarThreads(_ nodes: [UINode]) -> [(index: Int, thread: ClaudeUIState.Thread)] {
        nodes.indices.compactMap { i in
            guard nodes[i].role == "AXLink", sidebarLinkClasses.contains(where: { hasClasses(nodes[i].cls, $0) }),
                  let thread = thread(at: i, in: nodes) else { return nil }
            return (i, thread)
        }
    }

    public static func parse(_ nodes: [UINode]) -> ClaudeUIState {
        var state = ClaudeUIState()
        state.threads = sidebarThreads(nodes).map(\.thread)
        for node in nodes {
            switch node.role {
            case "AXHeading" where hasClasses(node.cls, headingClasses):
                state.openTitle = node.title
            case "AXButton" where node.title == "Stop":
                state.openStopVisible = true
            case "AXButton" where hasClasses(node.cls, stepClasses) && node.title?.hasSuffix(" running") == true:
                state.openStepRunning = true
            case "AXGroup" where node.subrole == "AXDocumentArticle" && node.title == "Currently streaming message":
                state.openStreaming = true
            default:
                break
            }
        }
        return state
    }

    private static func thread(at index: Int, in nodes: [UINode]) -> ClaudeUIState.Thread? {
        let inside = nodes.descendants(of: index)
        let texts = inside.filter { $0.role == "AXStaticText" }.compactMap(\.value)
        guard let title = texts.first else { return nil }
        let id = inside.lazy.compactMap(\.dom).compactMap { dom -> String? in
            let range = NSRange(dom.startIndex..., in: dom)
            guard let m = idPattern.firstMatch(in: dom, range: range), let r = Range(m.range(at: 1), in: dom) else { return nil }
            return String(dom[r])
        }.first
        // After the title: who started it (side sessions only), its status if it has one, then its folder and PRs.
        let details = texts.dropFirst()
        let isSideSession = details.first?.hasPrefix("Started by ") == true
        return .init(key: id ?? "title:\(title)", title: title,
                     status: status(isSideSession ? details.dropFirst().first : details.first), isSideSession: isSideSession)
    }

    static func status(_ subtitle: String?) -> ClaudeUIState.Status {
        guard let s = subtitle?.lowercased() else { return .idle }
        if s == "running" { return .running }
        if s.hasPrefix("unread") { return .unread }
        // Whole words: a row without a status has its folder's name here, which may contain one of them.
        let words = s.split(separator: " ")
        if s.contains("waiting for you") || ["needs", "approval", "permission", "input"].contains(where: words.contains) { return .needsInput }
        return .idle
    }
}
