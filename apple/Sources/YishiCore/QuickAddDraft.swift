import Foundation

/// What the small New Task sheet holds: a title and three choices.
public struct QuickAddDraft: Equatable, Sendable {
    /// Where the list will show the task, and why.
    public struct Place: Equatable, Sendable {
        public enum Section: Sendable { case undated, today, later }

        public let section: Section
        public let isUrgent: Bool
        public let isOverdue: Bool
        public let minutes: Int
    }

    public var title = ""
    public var due = DueChoice()
    public var importanceScore = TaskImportancePreset.important.score
    /// `nil` leaves the estimate to the app.
    public var minutes: Int?

    public init() {}

    public var trimmedTitle: String { TaskDraft.singleLine(title) }
}

extension PomodoroEngine {
    /// Adds the task, or does nothing while the title is empty.
    @discardableResult
    public func addTask(_ draft: QuickAddDraft, calendar: Calendar) -> TaskItem? {
        addTask(
            title: draft.trimmedTitle, importanceScore: draft.importanceScore,
            deadline: draft.due.deadline(calendar: calendar), isDueAllDay: draft.due.isAllDay,
            reminder: draft.due.defaultReminder, userOverrideMinutes: draft.minutes, select: false, calendar: calendar
        )
    }

    /// Uses the rules of the list and the radar, so the sheet and the list agree. `nil` until a title is typed.
    public func place(of draft: QuickAddDraft, calendar: Calendar) -> QuickAddDraft.Place? {
        guard !draft.trimmedTitle.isEmpty else { return nil }
        let now = currentDate
        let task = TaskItem(
            title: draft.trimmedTitle, importanceScore: draft.importanceScore,
            deadline: draft.due.deadline(calendar: calendar), isDueAllDay: draft.due.isAllDay,
            userOverrideMinutes: draft.minutes, createdAt: now
        )
        let estimate = estimate(for: task)
        let evaluation = PlanningEngine.evaluateSingle(task: task, estimate: estimate, now: now, calendar: calendar)
        let groups = PlanningTaskGroups(tasks: [task], now: now, calendar: calendar, timeZone: calendar.timeZone)
        return QuickAddDraft.Place(
            section: !groups.later.isEmpty ? .later : groups.today.isEmpty ? .undated : .today,
            isUrgent: evaluation.isUrgent, isOverdue: evaluation.slackStatus == .overdue,
            minutes: evaluation.estimate.activeEstimateMinutes
        )
    }
}
