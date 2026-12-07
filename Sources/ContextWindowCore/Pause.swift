import Foundation

/// Pausing from the menu bar menu: until you resume, for an hour, or until tomorrow morning. While paused, neither the
/// game nor the glance list appears on its own. A pause with an end lifts itself when that time comes.
public struct Pause: Equatable, Sendable {
    public enum Length: Sendable, CaseIterable {
        case untilResumed, oneHour, untilTomorrow
    }

    /// How the menu describes a pause in effect.
    public enum Description: Equatable, Sendable {
        /// "Paused"
        case untilResumed
        /// "Paused until 3:45 PM": ends later today.
        case untilTime(Date)
        /// "Paused until 8:00 AM tomorrow": ends tomorrow.
        case untilTomorrow(Date)
        /// "Paused until Dec 9, 3:45 PM": anything further off.
        case untilDate(Date)
    }

    /// When the pause ends; `nil` when not paused, `.distantFuture` until resumed.
    public private(set) var until: Date?

    public init(until: Date? = nil) {
        self.until = until
    }

    public static func starting(_ length: Length, at now: Date, calendar: Calendar = .current) -> Pause {
        switch length {
        case .untilResumed: Pause(until: .distantFuture)
        case .oneHour: Pause(until: now.addingTimeInterval(3600))
        case .untilTomorrow: Pause(until: nextMorning(after: now, calendar: calendar))
        }
    }

    /// Until tomorrow means until the morning: 8 AM on the next day, or 8 AM today when it's still the small
    /// hours (before 4 AM), since that's the morning after tonight.
    public static let morningHour = 8
    static let smallHoursEnd = 4

    static func nextMorning(after now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        let day = calendar.component(.hour, from: now) < smallHoursEnd ? today : today.addingDays(1, calendar: calendar)
        return calendar.date(bySettingHour: morningHour, minute: 0, second: 0, of: day) ?? day.addingTimeInterval(Double(morningHour) * 3600)
    }

    public func isActive(at now: Date) -> Bool {
        guard let until else { return false }
        return now < until
    }

    /// True once a pause with an end has run out: the moment to clear it.
    public func hasEnded(at now: Date) -> Bool {
        guard let until else { return false }
        return now >= until
    }

    public mutating func resume() {
        until = nil
    }

    public func description(at now: Date, calendar: Calendar = .current) -> Description? {
        guard let until, isActive(at: now) else { return nil }
        if until == .distantFuture { return .untilResumed }
        if calendar.isDate(until, inSameDayAs: now) { return .untilTime(until) }
        if calendar.isDate(until, inSameDayAs: calendar.startOfDay(for: now).addingDays(1, calendar: calendar)) {
            return .untilTomorrow(until)
        }
        return .untilDate(until)
    }

    // MARK: Stored form

    /// The pause as stored in UserDefaults: its end in seconds since 1970, -1 until resumed, absent when not paused.
    public var storedValue: Double? {
        guard let until else { return nil }
        return until == .distantFuture ? -1 : until.timeIntervalSince1970
    }

    public init(storedValue: Double?) {
        guard let storedValue, storedValue.isFinite else { self.init(); return }
        self.init(until: storedValue < 0 ? .distantFuture : Date(timeIntervalSince1970: storedValue))
    }
}

private extension Date {
    func addingDays(_ days: Int, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: days, to: self) ?? addingTimeInterval(Double(days) * 86400)
    }
}
