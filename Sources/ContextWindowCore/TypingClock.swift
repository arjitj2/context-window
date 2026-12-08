import Foundation

/// How long since you last typed, from macOS's "seconds since the last key press", sampled every 50 ms.
/// A key pressed while ⌘ or ⌃ is held (a screenshot, copy and paste, switching apps) is a shortcut, not
/// typing, so it doesn't hide the panel or hold it back. macOS reports only the time of the last key, so
/// each new key is classified by the modifiers held now or at the previous sample (a quick shortcut can
/// let go of ⌘ between the two).
public struct TypingClock: Sendable {
    private var lastKeyAt: Date?
    private var lastTypedAt: Date?
    private var heldBefore = false

    public init() {}

    /// Returns seconds since the last key that wasn't part of a shortcut.
    public mutating func sample(now: Date, secondsSinceLastKey: TimeInterval, shortcutHeld: Bool) -> TimeInterval {
        defer { heldBefore = shortcutHeld }
        guard secondsSinceLastKey.isFinite else { return secondsSinceLastKey }
        let keyAt = now.addingTimeInterval(-secondsSinceLastKey)
        let isNew = lastKeyAt.map { keyAt.timeIntervalSince($0) > 0.01 } ?? true
        if isNew {
            let shortcut = lastKeyAt != nil && (shortcutHeld || heldBefore)
            if !shortcut { lastTypedAt = keyAt }
            lastKeyAt = keyAt
        }
        return now.timeIntervalSince(lastTypedAt ?? keyAt)
    }
}
