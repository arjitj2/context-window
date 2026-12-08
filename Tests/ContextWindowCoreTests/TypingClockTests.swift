import Foundation
import Testing
@testable import ContextWindowCore

private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 15_000_000 + s) }
private func close(_ a: TimeInterval, _ b: TimeInterval) -> Bool { a == b || abs(a - b) < 0.0001 }

@Test func plainKeysAreTyping() {
    var clock = TypingClock()
    #expect(close(clock.sample(now: t(10), secondsSinceLastKey: 6, shortcutHeld: false), 6))
    #expect(close(clock.sample(now: t(12), secondsSinceLastKey: 0.1, shortcutHeld: false), 0.1))
}

@Test func aShortcutIsNotTyping() {
    // ⌘⇧4 for a screenshot: the key arrives with ⌘ held.
    var clock = TypingClock()
    _ = clock.sample(now: t(10), secondsSinceLastKey: 6, shortcutHeld: false)    // last typed at 4
    #expect(close(clock.sample(now: t(20), secondsSinceLastKey: 0.05, shortcutHeld: true), 16))
    #expect(close(clock.sample(now: t(21), secondsSinceLastKey: 1.05, shortcutHeld: false), 17))  // same key, ⌘ let go
}

@Test func aModifierLetGoJustBeforeTheSampleStillCounts() {
    // ⌘ held at the previous sample, released by this one: the key came with ⌘ down.
    var clock = TypingClock()
    _ = clock.sample(now: t(10), secondsSinceLastKey: 6, shortcutHeld: false)
    _ = clock.sample(now: t(19.95), secondsSinceLastKey: 15.95, shortcutHeld: true)
    #expect(close(clock.sample(now: t(20), secondsSinceLastKey: 0.02, shortcutHeld: false), 16))
}

@Test func typingAfterAShortcutCountsAgain() {
    var clock = TypingClock()
    _ = clock.sample(now: t(10), secondsSinceLastKey: 6, shortcutHeld: false)
    _ = clock.sample(now: t(20), secondsSinceLastKey: 0.05, shortcutHeld: true)
    _ = clock.sample(now: t(25), secondsSinceLastKey: 5.05, shortcutHeld: false)
    #expect(close(clock.sample(now: t(30), secondsSinceLastKey: 0.2, shortcutHeld: false), 0.2))
}

@Test func noKeySinceStartupIsAlwaysQuiet() {
    var clock = TypingClock()
    #expect(clock.sample(now: t(10), secondsSinceLastKey: .infinity, shortcutHeld: false) == .infinity)
}
