import Foundation

/// A due date as the date menu of the task forms holds it.
public struct DueChoice: Equatable, Sendable {
    public enum Day: Hashable, Sendable, CaseIterable {
        case none, today, tomorrow, nextMonday, other
    }

    /// The chosen day and a time. An all-day date keeps the time that it gets when All day is turned off.
    public var date: Date?
    public var isAllDay = true
    /// `Day.other` was chosen, so the date has a row of its own, whatever day the person picks there.
    private var picksDate = false

    public init() {}

    public init(_ task: TaskItem, calendar: Calendar) {
        guard let deadline = task.deadline else { return }
        isAllDay = task.isDueAllDay
        let day = isAllDay ? TaskItem.localDate(forEncodedAllDay: deadline, calendar: calendar) : deadline
        date = TaskDraft.dueDate(day: day, time: isAllDay ? nil : deadline, calendar: calendar)
    }

    /// The menu item that has the checkmark.
    public func day(now: Date, calendar: Calendar) -> Day {
        guard let date else { return .none }
        guard !picksDate else { return .other }
        return [Day.today, .tomorrow, .nextMonday].first {
            Self.start(of: $0, now: now, calendar: calendar).map { calendar.isDate($0, inSameDayAs: date) } ?? false
        } ?? .other
    }

    /// Another day keeps the time and All day. The first date is all day, but `Day.other` offers a time at once.
    public mutating func choose(_ day: Day, now: Date, calendar: Calendar) {
        switch day {
        case .none:
            self = DueChoice()
        case .other:
            if date == nil {
                date = Self.date(of: .tomorrow, time: nil, now: now, calendar: calendar)
                isAllDay = false
            }
            picksDate = true
        case .today, .tomorrow, .nextMonday:
            date = Self.date(of: day, time: date, now: now, calendar: calendar)
            picksDate = false
        }
    }

    /// What `choose` would make of the date, for the text of the menu item.
    public func date(choosing day: Day, now: Date, calendar: Calendar) -> Date? {
        Self.date(of: day, time: date, now: now, calendar: calendar)
    }

    public func deadline(calendar: Calendar) -> Date? {
        date.flatMap {
            isAllDay
                ? TaskItem.encodedAllDayDeadline(for: $0, calendar: calendar)
                : TaskDraft.dueDate(day: $0, time: $0, calendar: calendar)
        }
    }

    /// The reminder of a date that was just set.
    public var defaultReminder: TaskReminder? {
        date == nil ? nil : isAllDay ? .dayAtNine : .atTime
    }

    private static func date(of day: Day, time: Date?, now: Date, calendar: Calendar) -> Date? {
        start(of: day, now: now, calendar: calendar).flatMap {
            TaskDraft.dueDate(day: $0, time: time, calendar: calendar)
        }
    }

    private static func start(of day: Day, now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        return switch day {
        case .none, .other: nil
        case .today: today
        case .tomorrow: calendar.date(byAdding: .day, value: 1, to: today)
        case .nextMonday:
            calendar.nextDate(after: today, matching: DateComponents(hour: 0, weekday: 2), matchingPolicy: .nextTime)
        }
    }
}

/// The date of a task with the two choices that depend on it.
public struct TaskTiming: Equatable, Sendable {
    public var due = DueChoice() {
        didSet {
            guard due.date != nil else {
                reminder = nil
                repeatRule.preset = .never
                return
            }
            // A reminder for a time does not fit an all-day date, and the reverse. A removed one stays removed.
            if oldValue.date == nil || reminder != nil && oldValue.isAllDay != due.isAllDay {
                reminder = due.defaultReminder
            }
        }
    }
    public var reminder: TaskReminder?
    public private(set) var repeatRule = TaskRepeatRule(.never)

    public init() {}

    public init(_ task: TaskItem, calendar: Calendar) {
        due = DueChoice(task, calendar: calendar)
        reminder = task.reminder
        repeatRule = task.recurrence?.rule ?? TaskRepeatRule(.never)
    }

    public init(_ due: DueChoice) {
        self.due = due
        reminder = due.defaultReminder
    }

    /// A repeat needs a date, so it sets today when there is none.
    public mutating func setRepeatRule(_ rule: TaskRepeatRule, now: Date, calendar: Calendar) {
        if rule.preset != .never, due.date == nil { due.choose(.today, now: now, calendar: calendar) }
        repeatRule = rule
    }
}
