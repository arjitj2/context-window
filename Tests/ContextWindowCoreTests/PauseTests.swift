import Foundation
import Testing
@testable import ContextWindowCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    return c
}()

/// A time on a given December 2026 day, in the test calendar's time zone.
private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

@Test func notPausedByDefault() {
    let pause = Pause()
    #expect(!pause.isActive(at: at(7, 10)))
    #expect(pause.description(at: at(7, 10), calendar: calendar) == nil)
    #expect(pause.storedValue == nil)
}

@Test func pauseUntilResumedLastsUntilResumed() {
    var pause = Pause.starting(.untilResumed, at: at(7, 10), calendar: calendar)
    #expect(pause.isActive(at: at(7, 10)))
    #expect(pause.isActive(at: at(30, 23)))
    #expect(!pause.hasEnded(at: at(30, 23)))
    #expect(pause.description(at: at(8, 9), calendar: calendar) == .untilResumed)
    pause.resume()
    #expect(!pause.isActive(at: at(7, 10)))
}

@Test func pauseForAnHourEndsAnHourLater() {
    let pause = Pause.starting(.oneHour, at: at(7, 14, 45), calendar: calendar)
    #expect(pause.isActive(at: at(7, 15, 44)))
    #expect(!pause.isActive(at: at(7, 15, 45)))
    #expect(pause.hasEnded(at: at(7, 15, 45)))
    #expect(pause.description(at: at(7, 14, 45), calendar: calendar) == .untilTime(at(7, 15, 45)))
}

@Test func anHourPastMidnightIsShownAsTomorrow() {
    let pause = Pause.starting(.oneHour, at: at(7, 23, 30), calendar: calendar)
    #expect(pause.description(at: at(7, 23, 30), calendar: calendar) == .untilTomorrow(at(8, 0, 30)))
}

@Test func pauseUntilTomorrowEndsAt8InTheMorning() {
    let pause = Pause.starting(.untilTomorrow, at: at(7, 16, 20), calendar: calendar)
    #expect(pause.until == at(8, 8))
    #expect(pause.isActive(at: at(8, 7, 59)))
    #expect(!pause.isActive(at: at(8, 8)))
    #expect(pause.description(at: at(7, 16, 20), calendar: calendar) == .untilTomorrow(at(8, 8)))
}

@Test func pauseUntilTomorrowEarlyInTheMorningRunsToTheNextDay() {
    // At 7 AM, "tomorrow" is the next day, not an hour from now.
    #expect(Pause.starting(.untilTomorrow, at: at(8, 7), calendar: calendar).until == at(9, 8))
}

@Test func pauseUntilTomorrowInTheSmallHoursEndsThisMorning() {
    // At 1 AM you're still in last night: the morning after is a few hours away.
    let pause = Pause.starting(.untilTomorrow, at: at(8, 1, 15), calendar: calendar)
    #expect(pause.until == at(8, 8))
    #expect(pause.description(at: at(8, 1, 15), calendar: calendar) == .untilTime(at(8, 8)))
}

@Test func aPauseDaysAwayIsShownWithItsDate() {
    let pause = Pause(until: at(10, 9))
    #expect(pause.description(at: at(7, 12), calendar: calendar) == .untilDate(at(10, 9)))
}

@Test func storedPauseRoundTrips() {
    for length in Pause.Length.allCases {
        let pause = Pause.starting(length, at: at(7, 10, 5), calendar: calendar)
        #expect(Pause(storedValue: pause.storedValue) == pause)
    }
    #expect(Pause(storedValue: nil) == Pause())
    #expect(Pause(storedValue: .nan) == Pause())
}

@Test func aStoredPauseThatRanOutIsOver() {
    let pause = Pause(storedValue: Pause.starting(.oneHour, at: at(7, 10), calendar: calendar).storedValue)
    #expect(pause.hasEnded(at: at(7, 12)))
    #expect(!pause.isActive(at: at(7, 12)))
    #expect(pause.description(at: at(7, 12), calendar: calendar) == nil)
}
