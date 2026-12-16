import Foundation

/// "Did the user stay?" The game only pops up on its own while the user is still looking at a
/// conversation that's working: its app is frontmost and, for Claude Desktop, it's the session the
/// user switched to most recently. Moving to another app, browser tab or conversation means they
/// found something else to do, so the game stays out of the way.
public enum StayCheck {
    public static func stayed(working: [ConversationID], frontmostBundleID: String?, focusedClaudeSession: String?,
                              focusedCodexThread: String? = nil, focusedAntigravity: String? = nil) -> Bool {
        working.contains { isStaying($0, frontmostBundleID: frontmostBundleID, focusedClaudeSession: focusedClaudeSession,
                                     focusedCodexThread: focusedCodexThread, focusedAntigravity: focusedAntigravity) }
    }

    /// Focus value meaning "the app is in front but no thread is open" (e.g. Claude's new-thread screen logs
    /// focus `null`). Distinct from nil, which means "unknown": with no thread open the user isn't on any
    /// busy thread, while unknown focus falls back to app level and never hides the game.
    public static let noThread = "<none>"

    static let agentApps: [Agent] = [.claude, .codex, .antigravity]

    public static func isAgentApp(_ bundleID: String?) -> Bool {
        agent(forBundleID: bundleID) != nil
    }

    static func agent(forBundleID bundleID: String?) -> Agent? {
        agentApps.first { DeepLinker.bundleID(for: $0) == bundleID }
    }

    private static func focused(_ agent: Agent, claude: String?, codex: String?, antigravity: String?) -> String? {
        switch agent {
        case .claude: claude
        case .codex: codex
        case .antigravity: antigravity
        }
    }

    /// `focusedCodexThread`: the open Codex thread (a local id, or `title:<name>` for a cloud task); nil if unknown.
    /// `focusedAntigravity`: the open Antigravity conversation id; nil if unknown.
    public static func isStaying(_ id: ConversationID, frontmostBundleID: String?, focusedClaudeSession: String?,
                                 focusedCodexThread: String? = nil, focusedAntigravity: String? = nil) -> Bool {
        guard frontmostBundleID == DeepLinker.bundleID(for: id.agent) else { return false }
        if let focused = focused(id.agent, claude: focusedClaudeSession, codex: focusedCodexThread, antigravity: focusedAntigravity) {
            return focused == id.id
        }
        return true
    }

    /// The user is in the agent's app but on a thread that isn't busy (another Code thread, a cloud thread,
    /// a regular chat): they're doing something useful, so a game that's up should get out of the way.
    /// Other apps (Twitter, a browser) don't count. For Claude, unknown focus never hides; for Codex and
    /// Antigravity, unknown focus counts only when none of that app's turns is busy.
    public static func switchedAway(in queue: ConversationQueue, frontmostBundleID: String?, focusedClaudeSession: String?,
                                    focusedCodexThread: String? = nil, focusedAntigravity: String? = nil) -> Bool {
        guard let agent = agent(forBundleID: frontmostBundleID) else { return false }
        let busy = queue.conversations.values.filter { $0.state == .working && $0.id.agent == agent }
        if let focused = focused(agent, claude: focusedClaudeSession, codex: focusedCodexThread, antigravity: focusedAntigravity) {
            return !busy.contains { $0.id.id == focused }
        }
        return agent == .claude ? false : busy.isEmpty  // unknown: don't hide a busy Claude thread
    }

    /// Ready conversations the user is reading directly in their agent's app (its app in front, that
    /// thread open, panel not showing). They leave the queue as if opened from it. Unknown focus (nil) never counts.
    public static func seen(in queue: ConversationQueue, frontmostBundleID: String?, focusedClaudeSession: String?,
                            focusedCodexThread: String? = nil, focusedAntigravity: String? = nil, panelVisible: Bool) -> [ConversationID] {
        guard !panelVisible, let agent = agent(forBundleID: frontmostBundleID),
              let open = focused(agent, claude: focusedClaudeSession, codex: focusedCodexThread, antigravity: focusedAntigravity),
              open != noThread
        else { return [] }
        return queue.conversations.values
            .filter { $0.id.agent == agent && $0.state != .working && $0.id.id == open }
            .map(\.id)
    }
}
