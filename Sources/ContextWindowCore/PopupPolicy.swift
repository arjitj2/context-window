import Foundation

public enum Banner: Equatable, Sendable {
    case needsYou(title: String)
    case done(title: String)
}

/// Why a working turn isn't showing the game (for the debug log). nil means it would show.
public enum HoldReason: String, Sendable {
    case paused, dismissed, onOtherThread, tooSoon, userTyping
}

/// Decides when the game panel is on screen.
///
/// The game is offered for a busy turn (past `popupDelay`, the user isn't typing) wherever `eligible` allows:
/// the busy thread you're on. Arriving back on the busy thread (`onThread` turning true) offers it after
/// `arriveSettle`. Once shown, it stays while a thread it's eligible for is working or the user is playing,
/// then leaves `lingerAfterDone` later. A dismissal (Esc) lasts for the turns running then: the next prompt
/// is a new turn. A manual show (hotkey or menu) stays until `hide()`.
public struct PopupPolicy: Sendable {
    public var popupDelay: TimeInterval
    /// After the thread finishes: long enough to see its ✓ in the list.
    public var lingerAfterDone: TimeInterval = 2
    public static let arriveSettle: TimeInterval = 1.5
    /// Keyboard quiet needed before the game (re)appears. Matches the popup delay, so the game shows ~4 s
    /// after you send, whether it's a new prompt or a message queued while the agent works.
    public static let typingIdle: TimeInterval = 4
    public private(set) var isVisible = false

    private struct TurnKey: Hashable {
        let id: ConversationID
        let since: Date
        init(_ c: Conversation) {
            id = c.id
            since = c.since
        }
    }

    private var manual = false
    private var idleSince: Date?
    private var dismissed: Set<TurnKey> = []
    private var known: Set<TurnKey> = []
    /// When the user arrived on each busy thread (its start, if they were there when it began).
    private var arrivedAt: [TurnKey: Date] = [:]
    private var lastOnThread: [TurnKey: Bool] = [:]

    public init(popupDelay: TimeInterval) {
        self.popupDelay = popupDelay
    }

    @discardableResult
    public mutating func update(now: Date, queue: ConversationQueue, isPlaying: Bool, paused: Bool,
                                secondsSinceLastKey: TimeInterval = .infinity,
                                eligible: (ConversationID) -> Bool = { _ in true },
                                onThread: ((ConversationID) -> Bool)? = nil) -> Bool {
        let working = queue.conversations.values.filter { $0.state == .working }
        if let onThread {
            trackPresence(working, now: now, onThread: onThread)
        } else {
            trackPresence(working, now: now, onThread: eligible)
        }

        let busyHere = working.contains { eligible($0.id) }
        if busyHere || isPlaying {
            idleSince = nil
        } else if idleSince == nil {
            idleSince = now
        }

        if !isVisible {
            if working.contains(where: {
                holdReason(for: $0, now: now, paused: paused, staying: eligible($0.id), secondsSinceLastKey: secondsSinceLastKey) == nil
            }) {
                isVisible = true
            }
            return isVisible
        }

        if manual { return true }
        if paused, !isPlaying {
            isVisible = false
        } else if busyHere || isPlaying {
            isVisible = true
        } else if let idleSince, now.timeIntervalSince(idleSince) < lingerAfterDone {
            isVisible = true
        } else {
            isVisible = false
        }
        return isVisible
    }

    /// The single rule for auto-showing a working turn, with the reason when it's held back.
    public func holdReason(for c: Conversation, now: Date, paused: Bool, staying: Bool,
                           secondsSinceLastKey: TimeInterval = .infinity) -> HoldReason? {
        let key = TurnKey(c)
        if paused { return .paused }
        if dismissed.contains(key) { return .dismissed }
        if !staying { return .onOtherThread }
        if now < c.since.addingTimeInterval(popupDelay) { return .tooSoon }
        if let arrived = arrivedAt[key], now < arrived.addingTimeInterval(Self.arriveSettle) { return .tooSoon }
        if secondsSinceLastKey < Self.typingIdle { return .userTyping }
        return nil
    }

    private mutating func trackPresence(_ working: [Conversation], now: Date, onThread: (ConversationID) -> Bool) {
        let keys = Set(working.map(TurnKey.init))
        for c in working {
            let key = TurnKey(c)
            let firstSeen = known.insert(key).inserted
            let here = onThread(c.id)
            if here, firstSeen {
                arrivedAt[key] = c.since                       // they were there when it started
            } else if here, lastOnThread[key] == false {
                arrivedAt[key] = now                           // came back to the busy thread
            }
            lastOnThread[key] = here
        }
        known.formIntersection(keys)
        arrivedAt = arrivedAt.filter { keys.contains($0.key) }
        lastOnThread = lastOnThread.filter { keys.contains($0.key) }
        dismissed.formIntersection(keys)
    }

    public mutating func showManually(now: Date) {
        isVisible = true
        manual = true
    }

    public mutating func hide() {
        isVisible = false
        manual = false
    }

    /// The user doesn't want the game right now: hide, and don't auto-pop for these turns. The next prompt
    /// starts a new turn, and the game with it.
    public mutating func dismiss(queue: ConversationQueue) {
        hide()
        for c in queue.conversations.values where c.state == .working {
            dismissed.insert(TurnKey(c))
        }
    }

    public static func banner(for queue: ConversationQueue) -> Banner? {
        guard let next = queue.next() else { return nil }
        switch next.state {
        case .needsYou: return .needsYou(title: next.displayTitle)
        case .done: return .done(title: next.displayTitle)
        case .working: return nil
        }
    }
}
