import Foundation

public enum TaskReminder: String, CaseIterable, Codable, Hashable, Sendable {
    case atTime
    case fiveMinutesBefore
    case thirtyMinutesBefore
    case oneHourBefore
    case oneDayBefore
    case dayAtNine
    case dayBeforeAtNine

    public static func options(allDay: Bool) -> [Self] {
        allDay
            ? [.dayAtNine, .dayBeforeAtNine]
            : [.atTime, .fiveMinutesBefore, .thirtyMinutesBefore, .oneHourBefore, .oneDayBefore]
    }

    func fireDate(due: Date, allDay: Bool, calendar: Calendar) -> Date? {
        guard Self.options(allDay: allDay).contains(self) else { return nil }
        switch self {
        case .atTime:
            return due
        case .fiveMinutesBefore:
            return due.addingTimeInterval(-5 * 60)
        case .thirtyMinutesBefore:
            return due.addingTimeInterval(-30 * 60)
        case .oneHourBefore:
            return due.addingTimeInterval(-60 * 60)
        case .oneDayBefore:
            return calendar.date(byAdding: .day, value: -1, to: due)
        case .dayAtNine:
            return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: due)
        case .dayBeforeAtNine:
            guard let previous = calendar.date(byAdding: .day, value: -1, to: due) else { return nil }
            return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: previous)
        }
    }
}

extension TaskItem {
    /// All-day deadlines retain the selected civil day when synced to a different time zone.
    public static func encodedAllDayDeadline(for localDate: Date, calendar: Calendar = .current) -> Date {
        var utc = calendar
        utc.timeZone = .gmt
        return utc.date(from: calendar.dateComponents([.era, .year, .month, .day], from: localDate)) ?? localDate
    }

    public func displayDeadline(calendar: Calendar = .current) -> Date? {
        guard let deadline, isDueAllDay else { return deadline }
        return Self.localDate(forEncodedAllDay: deadline, calendar: calendar)
    }

    public static func localDate(forEncodedAllDay deadline: Date, calendar: Calendar = .current) -> Date {
        var utc = calendar
        utc.timeZone = .gmt
        return calendar.date(from: utc.dateComponents([.era, .year, .month, .day], from: deadline)) ?? deadline
    }

    public func effectiveDeadline(calendar: Calendar = .current) -> Date? {
        guard let deadline = displayDeadline(calendar: calendar) else { return nil }
        guard isDueAllDay else { return deadline }
        return calendar.dateInterval(of: .day, for: deadline)?.end.addingTimeInterval(-1) ?? deadline
    }

    public func reminderFireDate(calendar: Calendar = .current) -> Date? {
        guard isOpenForPlanning, let deadline = displayDeadline(calendar: calendar), let reminder else { return nil }
        return reminder.fireDate(due: deadline, allDay: isDueAllDay, calendar: calendar)
    }
}

public struct TaskReminderRequest: Equatable, Sendable {
    public static let identifierPrefix = "task-reminder."
    public let taskID: UUID
    public let title: String
    public let fireDate: Date

    public var id: String { Self.identifierPrefix + taskID.uuidString }

    public init(taskID: UUID, title: String, fireDate: Date) {
        self.taskID = taskID
        self.title = title
        self.fireDate = fireDate
    }

    public static func desired(for tasks: [TaskItem], after now: Date, calendar: Calendar = .current) -> [Self] {
        tasks.compactMap { task in
            guard let date = task.reminderFireDate(calendar: calendar) else { return nil }
            let fireDate = Date(timeIntervalSinceReferenceDate: date.timeIntervalSinceReferenceDate.rounded(.down))
            guard fireDate > now else { return nil }
            return Self(taskID: task.id, title: task.title, fireDate: fireDate)
        }
        .sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
    }
}

public struct TaskReminderChanges: Sendable {
    public let schedule: [TaskReminderRequest]
    public let cancel: [String]

    public init(desired: [TaskReminderRequest], pending: [TaskReminderRequest]) {
        let desiredIDs = Set(desired.map(\.id))
        let pendingByID = Dictionary(pending.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        schedule = desired.filter { pendingByID[$0.id] != $0 }
        cancel = pending.map(\.id).filter { !desiredIDs.contains($0) }
    }
}
