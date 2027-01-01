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
    public struct Due: Equatable, Codable, Sendable {
        public let date: Date
        public let isAllDay: Bool

        public init(date: Date, isAllDay: Bool) {
            self.date = date
            self.isAllDay = isAllDay
        }
    }

    public struct Member: Equatable, Codable, Sendable {
        public let taskID: UUID
        public let title: String
        /// The time that the task's reminder asks for.
        public let fireDate: Date
        /// The deadline as the task stores it. Requests of older versions have none.
        public private(set) var due: Due?
        /// The person asked to be reminded again at this time.
        public private(set) var postponedUntil: Date?

        public var deliveryDate: Date { postponedUntil ?? fireDate }

        init(taskID: UUID, title: String, fireDate: Date) {
            self.taskID = taskID
            self.title = title
            self.fireDate = fireDate
        }

        fileprivate init?(_ task: TaskItem, calendar: Calendar) {
            guard let fireDate = task.reminderFireDate(calendar: calendar), let deadline = task.deadline else { return nil }
            self.init(taskID: task.id, title: task.title, fireDate: fireDate.wholeSecond)
            due = Due(date: deadline, isAllDay: task.isDueAllDay)
        }

        fileprivate var minute: Int64 {
            Int64((deliveryDate.timeIntervalSinceReferenceDate / 60).rounded(.down))
        }

        /// Neither the reminder nor the date of the task changed since `other`.
        fileprivate func asksForSameReminder(as other: Self) -> Bool {
            taskID == other.taskID && fireDate == other.fireDate && (due == nil || other.due == nil || due == other.due)
        }

        fileprivate func postponed(until date: Date?) -> Self {
            var member = self
            member.postponedUntil = date
            return member
        }
    }

    private static let identifierPrefix = "task-reminder."
    /// How long a reminder waits after the person asks for it again.
    public static let postponement: TimeInterval = 10 * 60

    public let id: String
    public let members: [Member]
    public let fireDate: Date

    public var taskID: UUID? { members.count == 1 ? members.first?.taskID : nil }

    /// One or more members in the same minute.
    public init?(members: [Member], deliveryDate: Date? = nil) {
        guard let last = members.max(by: { $0.deliveryDate < $1.deliveryDate }),
              members.allSatisfy({ $0.minute == last.minute }) else { return nil }
        id = Self.identifierPrefix + (members.count == 1 ? last.taskID.uuidString : "minute.\(last.minute)")
        self.members = members
        // Deliver at the last member's time so a later member cannot be scheduled again after delivery.
        fireDate = deliveryDate ?? last.deliveryDate
    }

    public init(taskID: UUID, title: String, fireDate: Date, deliveryDate: Date? = nil) {
        id = Self.identifierPrefix + taskID.uuidString
        members = [Member(taskID: taskID, title: title, fireDate: fireDate)]
        self.fireDate = deliveryDate ?? fireDate
    }

    public static func owns(identifier: String) -> Bool {
        identifier.hasPrefix(identifierPrefix)
    }

    /// The pending requests hold the postponed times, so these last through an app restart without a field in the data.
    public static func desired(
        for tasks: [TaskItem], sessions: [FocusSession] = [], after now: Date,
        calendar: Calendar = .current, pending: [Self] = []
    ) -> [Self] {
        // Earlier members of a pending group are still waiting for delivery.
        let waiting = Dictionary(
            pending.filter { $0.fireDate > now }.flatMap { request in
                request.members.map { ($0.taskID, (member: $0, deliveryDate: request.fireDate)) }
            },
            uniquingKeysWith: { first, _ in first }
        )
        let ranked = PlanningEngine.evaluate(tasks: tasks, sessions: sessions, now: now).map(\.task)
        let groups = PlanningTaskGroups(tasks: ranked, now: now, calendar: calendar, timeZone: calendar.timeZone)
        let reminders = (groups.main + groups.later).compactMap { task -> Member? in
            guard let member = Member(task, calendar: calendar) else { return nil }
            if let old = waiting[task.id]?.member, old.asksForSameReminder(as: member) {
                return member.postponed(until: old.postponedUntil)
            }
            return member.fireDate > now ? member : nil
        }
        return Dictionary(grouping: reminders, by: \.minute).values.compactMap { members -> Self? in
            guard let first = members.first, let latest = members.map(\.deliveryDate).max() else { return nil }
            // If the last member was removed mid-minute, keep a delivery time for the members still waiting.
            let delivery = latest > now ? latest : waiting[first.taskID]?.deliveryDate
            return delivery.flatMap { Self(members: members, deliveryDate: $0) }
        }
        .sorted { $0.fireDate < $1.fireDate }
    }

    /// The reminder of one task again after `postponement`. Nil for several tasks, and when `tasks` shows that the task
    /// is done, gone or has another date. Pass nil while the tasks are unknown.
    public func postponed(at now: Date, tasks: [TaskItem]?, calendar: Calendar = .current) -> Self? {
        guard members.count == 1, var member = members.first else { return nil }
        if let tasks {
            guard let task = tasks.first(where: { $0.id == member.taskID }),
                  let current = Member(task, calendar: calendar), current.asksForSameReminder(as: member) else { return nil }
            member = current
        }
        return Self(members: [member.postponed(until: now.addingTimeInterval(Self.postponement).wholeSecond)])
    }

    /// The title does not count. A delivered notice keeps the old one, because a new title would also move the notice to
    /// the top as if it had just arrived.
    public func hasCurrentMember(in tasks: [UUID: TaskItem], calendar: Calendar = .current) -> Bool {
        members.contains { member in
            guard let task = tasks[member.taskID] else { return false }
            return Member(task, calendar: calendar)?.asksForSameReminder(as: member) == true
        }
    }
}

private extension Date {
    var wholeSecond: Date { Date(timeIntervalSinceReferenceDate: timeIntervalSinceReferenceDate.rounded(.down)) }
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
