import Foundation

/// A Schedule view follows the current day until the user selects another local date.
public struct ScheduleDaySelection: Sendable {
    private var selectedDay: Date?
    /// Counts returns to today. Each one shows the hours around now; every other day change keeps the hours on screen.
    public private(set) var nowRequests = 0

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

    /// Choosing Schedule again, its shortcut and Schedule links follow the current day again and show the hours around now.
    public mutating func returnToToday() {
        selectedDay = nil
        nowRequests += 1
    }

    public mutating func step(_ offset: Int, now: Date, calendar: Calendar) {
        guard let date = calendar.date(byAdding: .day, value: offset, to: day(at: now, calendar: calendar)) else { return }
        select(date, now: now, calendar: calendar)
    }
}
