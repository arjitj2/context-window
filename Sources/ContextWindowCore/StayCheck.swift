import Foundation

/// "Did the user stay?" The game only pops up on its own while the user is still looking at a
/// conversation that's working: its app is frontmost and, for Claude Desktop, it's the session the
/// user switched to most recently. Moving to another app, browser tab or conversation means they
/// found something else to do, so the game stays out of the way.
public enum StayCheck {
    public static func stayed(working: [ConversationID], frontmostBundleID: String?, focusedClaudeSession: String?,
                              focusedCodexThread: String? = nil) -> Bool {
        working.contains { isStaying($0, frontmostBundleID: frontmostBundleID, focusedClaudeSession: focusedClaudeSession,
                                     focusedCodexThread: focusedCodexThread) }
    }

    /// Focus value meaning "the app is in front but no thread is open" (e.g. Claude's new-thread screen logs
    /// focus `null`). Distinct from nil, which means "unknown": with no thread open the user isn't on any
    /// busy thread, while unknown focus falls back to app level and never hides the game.
    public static let noThread = "<none>"

    public static func isAgentApp(_ bundleID: String?) -> Bool {
        bundleID == DeepLinker.bundleID(for: .claude) || bundleID == DeepLinker.bundleID(for: .codex)
    }

    /// `focusedCodexThread`: the open Codex thread (a local id, or `title:<name>` for a cloud task); nil if unknown.
    public static func isStaying(_ id: ConversationID, frontmostBundleID: String?, focusedClaudeSession: String?,
                                 focusedCodexThread: String? = nil) -> Bool {
        guard frontmostBundleID == DeepLinker.bundleID(for: id.agent) else { return false }
        if id.agent == .claude, let focused = focusedClaudeSession { return focused == id.id }
        if id.agent == .codex, let focused = focusedCodexThread { return focused == id.id }
        return true
    }

    /// The user is in the agent's app but on a thread that isn't busy (another Code thread, a cloud thread,
    /// a regular chat): they're doing something useful, so a game that's up should get out of the way.
    /// Other apps (Twitter, a browser) don't count. For Codex the open thread is unknown, so only "no Codex
    /// turn is busy" counts.
    public static func switchedAway(in queue: ConversationQueue, frontmostBundleID: String?, focusedClaudeSession: String?,
                                    focusedCodexThread: String? = nil) -> Bool {
        let busy = queue.conversations.values.filter { $0.state == .working }
        switch frontmostBundleID {
        case DeepLinker.bundleID(for: .claude):
            guard let focused = focusedClaudeSession else { return false }  // unknown: don't hide
            return !busy.contains { $0.id.agent == .claude && $0.id.id == focused }
        case DeepLinker.bundleID(for: .codex):
            if let focused = focusedCodexThread { return !busy.contains { $0.id.agent == .codex && $0.id.id == focused } }
            return !busy.contains { $0.id.agent == .codex }
        default:
            return false
        }
    }

    /// Ready conversations the user is reading directly in Claude Desktop or Codex (its app in front, that
    /// thread open, panel not showing). They leave the queue as if opened from it. Unknown focus (nil) never counts.
    public static func seen(in queue: ConversationQueue, frontmostBundleID: String?, focusedClaudeSession: String?,
                            focusedCodexThread: String? = nil, panelVisible: Bool) -> [ConversationID] {
        guard !panelVisible else { return [] }
        let open: (agent: Agent, id: String)?
        switch frontmostBundleID {
        case DeepLinker.bundleID(for: .claude): open = focusedClaudeSession.map { (.claude, $0) }
        case DeepLinker.bundleID(for: .codex): open = focusedCodexThread.map { (.codex, $0) }
        default: open = nil
        }
        guard let open, open.id != noThread else { return [] }
        return queue.conversations.values
            .filter { $0.id.agent == open.agent && $0.state != .working && $0.id.id == open.id }
            .map(\.id)
    }
}
