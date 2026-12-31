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
    public struct Member: Equatable, Codable, Sendable {
        public let taskID: UUID
        public let title: String
        public let fireDate: Date

        fileprivate var minute: Int64 {
            Int64((fireDate.timeIntervalSinceReferenceDate / 60).rounded(.down))
        }
    }

    private static let identifierPrefix = "task-reminder."
    public let id: String
    public let members: [Member]
    public let fireDate: Date

    public var taskID: UUID? { members.count == 1 ? members.first?.taskID : nil }

    public init(taskID: UUID, title: String, fireDate: Date, deliveryDate: Date? = nil) {
        id = Self.identifierPrefix + taskID.uuidString
        members = [Member(taskID: taskID, title: title, fireDate: fireDate)]
        self.fireDate = deliveryDate ?? fireDate
    }

    public init?(mergedMembers: [Member], deliveryDate: Date? = nil) {
        guard mergedMembers.count > 1, let last = mergedMembers.max(by: { $0.fireDate < $1.fireDate }),
              mergedMembers.allSatisfy({ $0.minute == last.minute }) else { return nil }
        id = Self.identifierPrefix + "minute.\(last.minute)"
        members = mergedMembers
        // Deliver at the last member's time so a later member cannot be scheduled again after delivery.
        fireDate = deliveryDate ?? last.fireDate
    }

    public static func owns(identifier: String) -> Bool {
        identifier.hasPrefix(identifierPrefix)
    }

    public static func desired(
        for tasks: [TaskItem], sessions: [FocusSession] = [], after now: Date,
        calendar: Calendar = .current, pending: [Self] = []
    ) -> [Self] {
        // Earlier members of a pending group are still waiting for delivery.
        let waiting = Dictionary(
            pending.filter { $0.fireDate > now }.flatMap { request in
                request.members.map { ($0.taskID, (fireDate: $0.fireDate, deliveryDate: request.fireDate)) }
            },
            uniquingKeysWith: { first, _ in first }
        )
        let ranked = PlanningEngine.evaluate(tasks: tasks, sessions: sessions, now: now).map(\.task)
        let groups = PlanningTaskGroups(tasks: ranked, now: now, calendar: calendar, timeZone: calendar.timeZone)
        let reminders = (groups.main + groups.later).compactMap { task -> Member? in
            guard let fireDate = fireDate(for: task, calendar: calendar),
                  fireDate > now || waiting[task.id]?.fireDate == fireDate else { return nil }
            return Member(taskID: task.id, title: task.title, fireDate: fireDate)
        }
        return Dictionary(grouping: reminders, by: \.minute).values.compactMap { members -> Self? in
            guard let first = members.first, let latest = members.map(\.fireDate).max() else { return nil }
            // If the last member was removed mid-minute, keep a delivery time for the members still waiting.
            let delivery = latest > now ? latest : waiting[first.taskID]?.deliveryDate
            guard let delivery else { return nil }
            return Self(mergedMembers: members, deliveryDate: delivery) ?? Self(
                taskID: first.taskID, title: first.title, fireDate: first.fireDate, deliveryDate: delivery
            )
        }
        .sorted { $0.fireDate < $1.fireDate }
    }

    /// The title does not count. A delivered notice keeps the old one, because a new title would also move the notice to
    /// the top as if it had just arrived.
    public func hasCurrentMember(in tasks: [UUID: TaskItem], calendar: Calendar = .current) -> Bool {
        members.contains { member in
            guard let task = tasks[member.taskID] else { return false }
            return Self.fireDate(for: task, calendar: calendar) == member.fireDate
        }
    }

    private static func fireDate(for task: TaskItem, calendar: Calendar) -> Date? {
        task.reminderFireDate(calendar: calendar).map {
            Date(timeIntervalSinceReferenceDate: $0.timeIntervalSinceReferenceDate.rounded(.down))
        }
    }
}

public struct TaskReminderChanges: Sendable {
    public let schedule: [TaskReminderRequest]
    public let cancel: [String]

    public init(
        desired: [TaskReminderRequest], pending: [TaskReminderRequest], otherPendingIDs: [String] = [],
        reservedSlots: Int = 1
    ) {
        let unreadableReminders = otherPendingIDs.filter(TaskReminderRequest.owns(identifier:))
        let occupied = otherPendingIDs.count - unreadableReminders.count
        let available = max(0, 64 - occupied - reservedSlots)
        let nearest = desired.sorted { $0.fireDate < $1.fireDate }.prefix(available)
        let desiredIDs = Set(nearest.map(\.id))
        let pendingByID = Dictionary(pending.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        schedule = nearest.filter { pendingByID[$0.id] != $0 }
        cancel = (pending.map(\.id) + unreadableReminders).filter { !desiredIDs.contains($0) }
    }
}
