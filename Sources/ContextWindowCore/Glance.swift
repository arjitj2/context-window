import Foundation

/// Which panel to use: the game inside the agent apps, a glance at your threads everywhere else.
public enum PanelMode: Equatable, Sendable {
    case game, glance

    public static func `for`(frontmostBundleID: String?) -> PanelMode {
        StayCheck.isAgentApp(frontmostBundleID) ? .game : .glance
    }
}

/// When glance mode may show: always (while anything is working or ready), only once something is ready for
/// you, or never. Stored in config.json as its raw value; an unknown string reads as always.
public enum GlanceSetting: String, CaseIterable, Codable, Sendable {
    case always, whenReady, off

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = GlanceSetting(rawValue: raw) ?? .always
    }

    /// The menu's label.
    public var title: String {
        switch self {
        case .always: "Always"
        case .whenReady: "Only when something's ready"
        case .off: "Off"
        }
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
/// It appears about 4 seconds after you leave your agents, while any thread is working or ready, whenever
/// you're not typing: typing puts it away until you've been quiet for 4 seconds, as in the game. Esc
/// dismisses it until you switch to another app, a thread newly becomes ready, or you go back to your agents.
/// The glance setting can hold it back until something is ready, or turn it off; ⌃⌥Space shows it whatever
/// the setting.
public struct GlancePolicy: Sendable {
    public static let settle: TimeInterval = 4
    public private(set) var isVisible = false

    private var outsideSince: Date?
    /// Ready threads at the moment of dismissal; nil when not dismissed.
    private var dismissedWith: Set<ConversationID>?
    /// The app you dismissed it in. Switching to another app ends the dismissal.
    private var dismissedIn: String?
    private var currentApp: String?
    public var isDismissed: Bool { dismissedWith != nil }
    /// Shown with ⌃⌥Space: the setting doesn't apply until it's dismissed or you go back to your agents.
    private var shownNow = false

    public init() {}

    @discardableResult
    public mutating func update(now: Date, queue: ConversationQueue, inAgentApp: Bool, app: String? = nil,
                                secondsSinceLastKey: TimeInterval, setting: GlanceSetting = .always) -> Bool {
        currentApp = app
        if inAgentApp {
            outsideSince = nil
            dismissedWith = nil
            shownNow = false
            isVisible = false
            return false
        }
        if outsideSince == nil { outsideSince = now }
        if dismissedWith != nil, let app, let dismissedIn, app != dismissedIn {
            dismissedWith = nil  // you moved on to another app
        }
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
        if !shownNow {
            switch setting {
            case .always: break
            case .whenReady where !queue.readyIDs.isEmpty: break
            case .whenReady, .off:
                isVisible = false
                return false
            }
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
        shownNow = true
        isVisible = true
    }

    /// You typed while it was up: away until you've been quiet for 4 seconds. A ⌃⌥Space show ends here too.
    public mutating func hideWhileTyping() {
        shownNow = false
        isVisible = false
    }

    public mutating func dismiss(queue: ConversationQueue) {
        dismissedWith = queue.readyIDs
        dismissedIn = currentApp
        shownNow = false
        isVisible = false
    }
}
