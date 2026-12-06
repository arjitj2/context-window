import Foundation

/// What the first-launch Welcome window knows about this Mac.
public struct SetupFacts: Equatable, Sendable {
    /// Claude Desktop or Claude Code has been used here (`~/.claude` or Claude's app support folder exists).
    public var claudeFound: Bool
    /// Context Window's hooks are in `~/.claude/settings.json`.
    public var connected: Bool
    /// Codex has been used here (`~/.codex` exists).
    public var codexFound: Bool
    /// Accessibility is granted, so cloud threads are on.
    public var cloudOn: Bool

    public init(claudeFound: Bool, connected: Bool, codexFound: Bool, cloudOn: Bool) {
        self.claudeFound = claudeFound
        self.connected = connected
        self.codexFound = codexFound
        self.cloudOn = cloudOn
    }
}

/// One row of the Welcome window: a part of the setup, whether it's done, and the button that does it.
public struct SetupRow: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case claude, codex, cloud }
    public enum Status: Equatable, Sendable {
        /// Set up, or nothing to set up.
        case done
        /// Not set up yet; the row's button sets it up.
        case todo
        /// Optional, and off.
        case optional
    }

    public var kind: Kind
    public var title: String
    public var detail: String
    public var status: Status
    /// The button's title, or nil for no button.
    public var action: String?
}

/// The first-launch Welcome window's decisions: whether it appears, and what each row says.
public enum Welcome {
    /// Shown once, on a launch where Claude Code isn't connected and its Connect step was never declined
    /// (so an existing install that has already been set up never sees it).
    public static func shouldShow(welcomeShown: Bool, connectDeclined: Bool, connected: Bool) -> Bool {
        !welcomeShown && !connectDeclined && !connected
    }

    public static func rows(_ facts: SetupFacts) -> [SetupRow] {
        [claude(facts), codex(facts), cloud(facts)]
    }

    static func claude(_ facts: SetupFacts) -> SetupRow {
        if facts.connected {
            return SetupRow(kind: .claude, title: "Claude Code", detail: "Connected. Context Window sees when a Claude conversation is working, needs you or is done.",
                            status: .done, action: nil)
        }
        let detail = facts.claudeFound
            ? "Adds five hooks to ~/.claude/settings.json so Context Window sees when a Claude conversation is working, needs you or is done. You'll see the exact change first."
            : "Claude doesn't seem to be set up on this Mac. If you only use Codex, skip this."
        return SetupRow(kind: .claude, title: "Claude Code", detail: detail, status: .todo, action: "Connect…")
    }

    static func codex(_ facts: SetupFacts) -> SetupRow {
        let detail = facts.codexFound
            ? "Nothing to set up: Context Window reads Codex's session logs. If you only use Codex, you can skip Claude Code."
            : "Nothing to set up: when you use Codex, Context Window reads its session logs."
        return SetupRow(kind: .codex, title: "Codex", detail: detail, status: .done, action: nil)
    }

    static func cloud(_ facts: SetupFacts) -> SetupRow {
        if facts.cloudOn {
            return SetupRow(kind: .cloud, title: "Cloud threads", detail: "On. Context Window sees Claude cloud threads and Codex cloud tasks too.",
                            status: .done, action: nil)
        }
        return SetupRow(kind: .cloud, title: "Cloud threads (optional)",
                        detail: "To see Claude cloud threads and Codex cloud tasks, Context Window reads the Claude and Codex sidebars. Needs the Accessibility permission.",
                        status: .optional, action: "Turn On…")
    }
}
