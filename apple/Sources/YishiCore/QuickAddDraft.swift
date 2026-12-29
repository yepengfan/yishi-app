import Foundation

/// What the small New Task sheet holds: a title and three choices.
public struct QuickAddDraft: Equatable, Sendable {
    public enum Day: Hashable, Sendable, CaseIterable {
        case none, today, tomorrow, nextMonday, other
    }

    /// Where the list will show the task, and why.
    public struct Place: Equatable, Sendable {
        public enum Section: Sendable { case undated, today, later }

        public let section: Section
        public let isUrgent: Bool
        public let isOverdue: Bool
        public let minutes: Int
    }

    public var title = ""
    public var day = Day.none
    /// The date and time of `Day.other`.
    public var otherDate: Date
    public var importance = TaskImportancePreset.important
    /// `nil` leaves the estimate to the app.
    public var minutes: Int?

    public init(now: Date, calendar: Calendar) {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        otherDate = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    public var trimmedTitle: String { TaskDraft.singleLine(title) }

    public var isDueAllDay: Bool { day != .none && day != .other }

    public var reminder: TaskReminder? {
        switch day {
        case .none: nil
        case .today, .tomorrow, .nextMonday: .dayAtNine
        case .other: .atTime
        }
    }

    /// The chosen day as the calendar shows it.
    public func dueDay(now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        return switch day {
        case .none: nil
        case .today: today
        case .tomorrow: calendar.date(byAdding: .day, value: 1, to: today)
        case .nextMonday:
            calendar.nextDate(after: today, matching: DateComponents(hour: 0, weekday: 2), matchingPolicy: .nextTime)
        case .other: otherDate
        }
    }

    public func deadline(now: Date, calendar: Calendar) -> Date? {
        dueDay(now: now, calendar: calendar).map {
            isDueAllDay ? TaskItem.encodedAllDayDeadline(for: $0, calendar: calendar) : $0
        }
    }
}

extension PomodoroEngine {
    /// Adds the task, or does nothing while the title is empty.
    @discardableResult
    public func addTask(_ draft: QuickAddDraft, calendar: Calendar) -> TaskItem? {
        addTask(
            title: draft.trimmedTitle, importanceScore: draft.importance.score,
            deadline: draft.deadline(now: currentDate, calendar: calendar), isDueAllDay: draft.isDueAllDay,
            reminder: draft.reminder, userOverrideMinutes: draft.minutes, select: false, calendar: calendar
        )
    }

    /// Uses the rules of the list and the radar, so the sheet and the list agree. `nil` until a title is typed.
    public func place(of draft: QuickAddDraft, calendar: Calendar) -> QuickAddDraft.Place? {
        guard !draft.trimmedTitle.isEmpty else { return nil }
        let now = currentDate
        let task = TaskItem(
            title: draft.trimmedTitle, importanceScore: draft.importance.score,
            deadline: draft.deadline(now: now, calendar: calendar), isDueAllDay: draft.isDueAllDay,
            userOverrideMinutes: draft.minutes, createdAt: now
        )
        let estimate = DurationEstimator.estimate(for: task, allTasks: tasks, sessions: sessions)
        let evaluation = PlanningEngine.evaluateSingle(task: task, estimate: estimate, now: now, calendar: calendar)
        let groups = PlanningTaskGroups(tasks: [task], now: now, calendar: calendar, timeZone: calendar.timeZone)
        return QuickAddDraft.Place(
            section: !groups.later.isEmpty ? .later : groups.today.isEmpty ? .undated : .today,
            isUrgent: evaluation.isUrgent, isOverdue: evaluation.slackStatus == .overdue,
            minutes: evaluation.estimate.activeEstimateMinutes
        )
    }
}
