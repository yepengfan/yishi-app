import Foundation

public enum TaskRepeatPreset: String, CaseIterable, Codable, Hashable, Sendable {
    case never, daily, weekdays, weekends, weekly, biweekly, monthly, everyThreeMonths, everySixMonths, yearly, custom
}

public enum TaskRepeatFrequency: String, CaseIterable, Codable, Hashable, Sendable {
    case day, week, month, year

    fileprivate var foundation: Calendar.RecurrenceRule.Frequency {
        switch self {
        case .day: .daily
        case .week: .weekly
        case .month: .monthly
        case .year: .yearly
        }
    }
}

public enum TaskRepeatMonthPattern: Codable, Hashable, Sendable {
    case each
    case lastDay
    case nthWeekday(Int, Locale.Weekday)
}

public struct TaskRepeatRule: Codable, Hashable, Sendable {
    public var preset: TaskRepeatPreset
    public var frequency: TaskRepeatFrequency
    public var interval: Int
    public var weekdays: Set<Locale.Weekday>
    public var monthPattern: TaskRepeatMonthPattern
    /// A civil date encoded at midnight UTC, the same representation as an all-day deadline.
    public var endDate: Date?

    public init(
        _ preset: TaskRepeatPreset,
        frequency: TaskRepeatFrequency = .day,
        interval: Int = 1,
        weekdays: Set<Locale.Weekday> = [],
        monthPattern: TaskRepeatMonthPattern = .each,
        endDate: Date? = nil
    ) {
        self.preset = preset
        self.frequency = frequency
        self.interval = interval
        self.weekdays = weekdays
        self.monthPattern = monthPattern
        self.endDate = endDate
    }

    func hasSamePattern(as other: Self) -> Bool {
        guard preset == other.preset else { return false }
        guard preset == .custom else { return true }
        guard frequency == other.frequency, interval == other.interval else { return false }
        switch frequency {
        case .week: return weekdays == other.weekdays
        case .month: return monthPattern == other.monthPattern
        case .day, .year: return true
        }
    }
}

public struct TaskRecurrenceSchedule: Codable, Hashable, Sendable {
    public var rule: TaskRepeatRule
    public let anchor: Date
    private let calendar: Calendar
    private let allDay: Bool
    /// The date this occurrence has in the rhythm, while it is moved to another day. The same encoding as a deadline.
    public internal(set) var plannedDate: Date?

    public var anchorDayOfMonth: Int { recurrenceCalendar.component(.day, from: recurrenceAnchor) }

    public init(rule: TaskRepeatRule, anchor: Date, calendar: Calendar, allDay: Bool = false) {
        self.rule = rule
        self.anchor = anchor
        self.calendar = calendar
        self.allDay = allDay
    }

    private var recurrenceCalendar: Calendar {
        var value = calendar
        value.timeZone = .gmt
        return value
    }

    private var recurrenceAnchor: Date {
        allDay ? anchor : TaskItem.encodedAllDayDeadline(for: anchor, calendar: calendar)
    }

    public func next(after cutoff: Date) -> Date? {
        guard rule.preset != .never else { return nil }
        let cutoffDay = allDay ? cutoff : TaskItem.encodedAllDayDeadline(for: cutoff, calendar: calendar)
        guard cutoffDay < .distantFuture else { return nil }
        let days = foundationRule.recurrences(of: recurrenceAnchor, in: cutoffDay ..< .distantFuture)
        if allDay { return days.first { $0 > cutoff } }
        let time = calendar.dateComponents([.hour, .minute, .second], from: anchor)
        return days.lazy.compactMap { occurrence(on: $0, time: time) }.first { $0 > cutoff }
    }

    // Apply Reminders' DST policy to the time after the rule has matched the civil date.
    private func occurrence(on day: Date, time: DateComponents) -> Date? {
        let local = TaskItem.localDate(forEncodedAllDay: day, calendar: calendar)
        let beforeDay = calendar.startOfDay(for: local).addingTimeInterval(-1)
        return calendar.nextDate(
            after: beforeDay, matching: time,
            matchingPolicy: .nextTimePreservingSmallerComponents, repeatedTimePolicy: .first
        )
    }

    /// An all-day task follows the day of the device that completes it. A timed task keeps the zone of its rule.
    func next(afterDeadline deadline: Date, completedAt: Date, deviceCalendar: Calendar?) -> Date? {
        let cutoff = allDay
            ? TaskItem.encodedAllDayDeadline(for: completedAt, calendar: deviceCalendar ?? calendar)
            : completedAt
        return next(after: max(deadline, plannedDate ?? deadline, cutoff))
    }

    private var foundationRule: Calendar.RecurrenceRule {
        let settings = pattern
        return Calendar.RecurrenceRule(
            calendar: recurrenceCalendar, frequency: settings.frequency, interval: settings.interval, end: recurrenceEnd,
            matchingPolicy: settings.matchingPolicy, daysOfTheMonth: settings.monthDays, weekdays: settings.weekdays
        )
    }

    private var recurrenceEnd: Calendar.RecurrenceRule.End {
        guard let encoded = rule.endDate else { return .never }
        guard let end = recurrenceCalendar.dateInterval(of: .day, for: encoded)?.end else { return .afterDate(encoded) }
        return .afterDate(end.addingTimeInterval(-1))
    }

    private var pattern: FoundationPattern {
        switch rule.preset {
        case .never, .daily: FoundationPattern(.daily)
        case .weekdays: FoundationPattern(.weekly, weekdays: [.monday, .tuesday, .wednesday, .thursday, .friday])
        case .weekends: FoundationPattern(.weekly, weekdays: [.saturday, .sunday])
        case .weekly: FoundationPattern(.weekly)
        case .biweekly: FoundationPattern(.weekly, interval: 2)
        case .monthly: FoundationPattern(.monthly, matchingPolicy: .previousTimePreservingSmallerComponents)
        case .everyThreeMonths:
            FoundationPattern(.monthly, interval: 3, matchingPolicy: .previousTimePreservingSmallerComponents)
        case .everySixMonths:
            FoundationPattern(.monthly, interval: 6, matchingPolicy: .previousTimePreservingSmallerComponents)
        case .yearly: FoundationPattern(.yearly, matchingPolicy: .previousTimePreservingSmallerComponents)
        case .custom: customPattern
        }
    }

    private var customPattern: FoundationPattern {
        var pattern = FoundationPattern(rule.frequency.foundation, interval: max(1, rule.interval))
        if rule.frequency == .year {
            pattern.matchingPolicy = .previousTimePreservingSmallerComponents
        } else if rule.frequency == .week {
            pattern.weekdays = rule.weekdays.sorted { $0.rawValue < $1.rawValue }.map { .every($0) }
        } else if rule.frequency == .month {
            pattern.matchingPolicy = .strict
            switch rule.monthPattern {
            case .each: pattern.monthDays = [anchorDayOfMonth]
            case .lastDay: pattern.monthDays = [-1]
            case .nthWeekday(let ordinal, let weekday):
                // Foundation on macOS 26 can ignore .nth. Intersect the weekday with its
                // seven possible day numbers, counted from the end for the last weekday.
                pattern.weekdays = [.every(weekday)]
                if ordinal == -1 {
                    pattern.monthDays = Array(-7 ... -1)
                } else {
                    let first = (min(max(ordinal, 1), 5) - 1) * 7 + 1
                    pattern.monthDays = Array(first ... min(first + 6, 31))
                }
            }
        }
        return pattern
    }
}

private struct FoundationPattern {
    let frequency: Calendar.RecurrenceRule.Frequency
    let interval: Int
    var matchingPolicy: Calendar.MatchingPolicy
    var weekdays: [Calendar.RecurrenceRule.Weekday]
    var monthDays: [Int] = []

    init(
        _ frequency: Calendar.RecurrenceRule.Frequency,
        interval: Int = 1,
        matchingPolicy: Calendar.MatchingPolicy = .nextTimePreservingSmallerComponents,
        weekdays: [Locale.Weekday] = []
    ) {
        self.frequency = frequency
        self.interval = interval
        self.matchingPolicy = matchingPolicy
        self.weekdays = weekdays.map { .every($0) }
    }
}
