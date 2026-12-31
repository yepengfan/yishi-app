import Foundation

/// One row of the Completed page.
public struct CompletedTask: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    /// Missing on a few tasks of old versions, which stand under the day they were created.
    public let completedAt: Date?
    /// The focus time of all sessions, rounded. Zero when the task was never timed.
    public let actualMinutes: Int
}

/// The tasks completed on one day, the newest first.
public struct CompletedTaskDay: Identifiable, Equatable, Sendable {
    public let day: Date
    public internal(set) var tasks: [CompletedTask]

    public var id: Date { day }
}

/// A restored task that can still go back to the completed ones.
public struct RestoredTaskUndoNotice: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let restoredAt: Date
    /// The task as it was before.
    let completed: TaskItem

    public var taskTitle: String { completed.title }
    public var expiresAt: Date { restoredAt.addingTimeInterval(CompletedTaskUndoNotice.defaultDisplayDuration) }
}

extension PomodoroEngine {
    public var hasCompletedTasks: Bool { tasks.contains { $0.isCompleted || $0.completedAt != nil } }

    /// The completed tasks whose title contains the search text, by day. Goes over the sessions once for all rows.
    public func completedTaskDays(matching search: String = "", calendar: Calendar) -> [CompletedTaskDay] {
        let search = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let seconds = sessions.reduce(into: [UUID: Double]()) { $0[$1.taskID, default: 0] += $1.actualSeconds }
        var days: [CompletedTaskDay] = []
        var interval: DateInterval?
        for task in completedTasksSortedByRecency where search.isEmpty || task.title.localizedStandardContains(search) {
            let date = task.completedAt ?? task.createdAt
            let row = CompletedTask(
                id: task.id, title: task.title, completedAt: task.completedAt,
                actualMinutes: Int((seconds[task.id, default: 0] / 60).rounded())
            )
            // An interval contains its end, which is already the next day.
            if let interval, !days.isEmpty, date >= interval.start, date < interval.end {
                days[days.count - 1].tasks.append(row)
            } else {
                interval = calendar.dateInterval(of: .day, for: date)
                days.append(CompletedTaskDay(day: interval?.start ?? date, tasks: [row]))
            }
        }
        return days
    }

    /// Restores a completed task back to the active radar and Next ranking while keeping its logged focus history.
    @discardableResult
    public func restoreTask(_ taskID: UUID) -> TaskItem? {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }) else { return nil }
        let completed = tasks[index]
        guard completed.isCompleted || completed.completedAt != nil else { return nil }
        tasks[index].isCompleted = false
        tasks[index].completedAt = nil
        tasks[index].recurrence = nil
        tasks[index].recurrenceSeriesID = nil
        tasks[index].recurrencePredecessorID = nil
        if selectedTaskID == nil { selectedTaskID = taskID }
        // Only the newest action can be undone.
        pendingUndoCompletion = nil
        heldDeletion = nil
        pendingSessionChange = nil
        pendingMove = nil
        pendingRestore = RestoredTaskUndoNotice(id: UUID(), restoredAt: currentDate, completed: completed)
        persist()
        return tasks[index]
    }

    /// The restored task, unless the time to undo is over or the task was timed, completed or deleted since.
    public func activeRestoreUndo(at now: Date? = nil) -> RestoredTaskUndoNotice? {
        guard let notice = pendingRestore, now ?? currentDate < notice.expiresAt,
              let task = tasks.first(where: { $0.id == notice.completed.id }), !task.isCompleted, task.completedAt == nil,
              presentedTimerTarget != .task(task.id),
              !sessions.contains(where: { $0.taskID == task.id && $0.endedAt > notice.restoredAt }) else { return nil }
        return notice
    }

    /// Completes the restored task again at its old time and in its old series. Sync sends this as the newer change,
    /// and no other field of the task was touched, so an edit from another device stays.
    public func undoTaskRestore() {
        guard let completed = activeRestoreUndo()?.completed,
              let index = tasks.firstIndex(where: { $0.id == completed.id }) else { return }
        tasks[index].isCompleted = completed.isCompleted
        tasks[index].completedAt = completed.completedAt
        tasks[index].recurrence = completed.recurrence
        tasks[index].recurrenceSeriesID = completed.recurrenceSeriesID
        tasks[index].recurrencePredecessorID = completed.recurrencePredecessorID
        pendingRestore = nil
        if inspectedTaskID == completed.id { inspectedTaskID = nil }
        if selectedTaskID == completed.id { selectedTaskID = nextTaskEvaluation()?.task.id }
        persist()
    }
}
