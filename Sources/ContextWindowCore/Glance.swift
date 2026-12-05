import Foundation

/// Which panel to use: the game inside the agent apps, a glance at your threads everywhere else.
public enum PanelMode: Equatable, Sendable {
    case game, glance

    public static func `for`(frontmostBundleID: String?) -> PanelMode {
        StayCheck.isAgentApp(frontmostBundleID) ? .game : .glance
    }
}

extension ConversationQueue {
    /// How long your agents have been waiting on you: since the oldest conversation that's ready for you
    /// (done or needs you) became ready, or since you last answered an agent, whichever is later.
    /// nil when nothing is ready.
    public var waitingSince: Date? {
        guard let oldest = conversations.values.filter({ $0.state != .working }).map(\.since).min() else { return nil }
        return max(oldest, lastAnsweredAt ?? oldest)
    }

    var readyIDs: Set<ConversationID> {
        Set(conversations.values.filter { $0.state != .working }.map(\.id))
    }
}

/// When the glance panel (the thread list, no game) is up, outside the agent apps.
/// It appears about 4 seconds after you leave your agents, while any thread is working or ready, and not
/// while you're typing. Typing there (or Esc) dismisses it until a thread newly becomes ready, or until
/// you go back to your agents.
public struct GlancePolicy: Sendable {
    public static let settle: TimeInterval = 4
    public private(set) var isVisible = false

    private var outsideSince: Date?
    /// Ready threads at the moment of dismissal; nil when not dismissed.
    private var dismissedWith: Set<ConversationID>?

    public init() {}

    @discardableResult
    public mutating func update(now: Date, queue: ConversationQueue, inAgentApp: Bool, secondsSinceLastKey: TimeInterval) -> Bool {
        if inAgentApp {
            outsideSince = nil
            dismissedWith = nil
            isVisible = false
            return false
        }
        if outsideSince == nil { outsideSince = now }
        if let dismissed = dismissedWith {
            guard !queue.readyIDs.subtracting(dismissed).isEmpty else {
                isVisible = false
                return false
            }
            dismissedWith = nil  // something new is ready: worth telling you about again
        }
        guard !queue.conversations.isEmpty else {
            isVisible = false
            return false
        }
        if isVisible { return true }
        if let since = outsideSince, now.timeIntervalSince(since) >= Self.settle, secondsSinceLastKey >= PopupPolicy.typingIdle {
            isVisible = true
        }
        return isVisible
    }

    /// ⌃⌥Space: show it now, even if it was dismissed.
    public mutating func showNow() {
        dismissedWith = nil
        isVisible = true
    }

    public mutating func dismiss(queue: ConversationQueue) {
        dismissedWith = queue.readyIDs
        isVisible = false
    }
}
