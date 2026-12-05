import Foundation

/// When bare Space should grab the game. It's only armed while the game is showing, the user isn't
/// already playing, and the keyboard has been idle long enough that a space can't be mid-sentence.
public enum SpaceArming {
    public static let idleThreshold: TimeInterval = 1.5
    /// Keystrokes this soon after the panel appears were already in flight; they don't count as "typing over it".
    public static let appearGrace: TimeInterval = 0.4

    /// The user typed somewhere else while the game was showing (and they weren't playing): they want to
    /// work, so the game should get out of the way.
    public static func typedWhileShown(secondsSinceLastKey: TimeInterval, secondsSinceShown: TimeInterval, playing: Bool) -> Bool {
        !playing && secondsSinceLastKey < secondsSinceShown - appearGrace
    }

    /// `secondsSinceShown`: how long the panel has been up. Any keystroke since then (the user is typing
    /// elsewhere while waiting) keeps Space disarmed until the next popup.
    public static func shouldArm(enabled: Bool, panelVisible: Bool, playing: Bool, secondsSinceLastKey: TimeInterval,
                                 secondsSinceShown: TimeInterval = 0) -> Bool {
        enabled && panelVisible && !playing && secondsSinceLastKey >= idleThreshold && secondsSinceLastKey >= secondsSinceShown
    }
}
