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

@Test func anHourPastMidnightIsShownWithItsDate() {
    let pause = Pause.starting(.oneHour, at: at(7, 23, 30), calendar: calendar)
    #expect(pause.description(at: at(7, 23, 30), calendar: calendar) == .untilDate(at(8, 0, 30)))
}

@Test func pauseUntilTomorrowEndsAtTheStartOfTheNextDay() {
    let pause = Pause.starting(.untilTomorrow, at: at(7, 16, 20), calendar: calendar)
    #expect(pause.until == at(8, 0))
    #expect(pause.isActive(at: at(7, 23, 59)))
    #expect(!pause.isActive(at: at(8, 0)))
    #expect(pause.description(at: at(7, 16, 20), calendar: calendar) == .untilTomorrow)
}

@Test func pauseUntilTomorrowAfterMidnightRunsToTheNextMidnight() {
    let pause = Pause.starting(.untilTomorrow, at: at(8, 1, 15), calendar: calendar)
    #expect(pause.until == at(9, 0))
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
