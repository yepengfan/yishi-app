import Foundation

/// A Schedule view follows the current day until the user selects another local date.
public struct ScheduleDaySelection: Sendable {
    private var selectedDay: Date?

    public init() {}

    public func day(at now: Date, calendar: Calendar) -> Date {
        calendar.startOfDay(for: selectedDay ?? now)
    }

    public func isToday(at now: Date, calendar: Calendar) -> Bool {
        calendar.isDate(day(at: now, calendar: calendar), inSameDayAs: now)
    }

    public mutating func select(_ date: Date, now: Date, calendar: Calendar) {
        selectedDay = calendar.isDate(date, inSameDayAs: now) ? nil : calendar.startOfDay(for: date)
    }

    public mutating func step(_ offset: Int, now: Date, calendar: Calendar) {
        guard let date = calendar.date(byAdding: .day, value: offset, to: day(at: now, calendar: calendar)) else { return }
        select(date, now: now, calendar: calendar)
    }
}
