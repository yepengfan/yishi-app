import Foundation

public enum TaskMoveDay: Equatable, Sendable {
    case today
    case tomorrow
}

/// A task that got a new day from its row and can still be put back.
public struct TaskMoveUndoNotice: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let day: TaskMoveDay
    public let movedAt: Date
    let original: TaskItem
    let moved: TaskItem

    public var taskTitle: String { original.title }
    public var expiresAt: Date { movedAt.addingTimeInterval(CompletedTaskUndoNotice.defaultDisplayDuration) }
}

extension PomodoroEngine {
    /// Gives a task another day and keeps its time. A task without a date gets a whole day.
    ///
    /// Of a repeating task only this occurrence moves. Its rhythm stays, unlike after a new date on the task page.
    public func moveTask(_ taskID: UUID, to day: TaskMoveDay, calendar: Calendar = .current) {
        let now = currentDate
        guard activeSession?.taskID != taskID,
              let index = tasks.firstIndex(where: { $0.id == taskID && $0.isOpenForPlanning }),
              let target = calendar.date(byAdding: .day, value: day == .today ? 0 : 1, to: calendar.startOfDay(for: now)),
              let deadline = tasks[index].deadline(on: target, calendar: calendar) else { return }
        let original = tasks[index]
        tasks[index].isDueAllDay = original.deadline == nil || original.isDueAllDay
        tasks[index].deadline = deadline
        tasks[index].dailyOrderPosition = nil
        if let planned = original.recurrence?.plannedDate ?? original.deadline {
            tasks[index].recurrence?.plannedDate = planned == deadline ? nil : planned
        }
        heldDeletion = nil
        pendingUndoCompletion = nil
        pendingRestore = nil
        pendingSessionChange = nil
        pendingMove = TaskMoveUndoNotice(id: UUID(), day: day, movedAt: now, original: original, moved: tasks[index])
        persist()
    }

    /// The moved task, unless the time to undo is over or its date changed again since.
    public func activeMoveUndo(at now: Date? = nil) -> TaskMoveUndoNotice? {
        guard let notice = pendingMove, now ?? currentDate < notice.expiresAt,
              let task = tasks.first(where: { $0.id == notice.moved.id }), task.isOpenForPlanning,
              task.hasSamePlace(as: notice.moved) else { return nil }
        return notice
    }

    /// Restores the date and the place in today's order. Every other field keeps what it got since.
    public func undoTaskMove() {
        guard let notice = activeMoveUndo(), let index = tasks.firstIndex(where: { $0.id == notice.moved.id }) else { return }
        tasks[index].deadline = notice.original.deadline
        tasks[index].isDueAllDay = notice.original.isDueAllDay
        tasks[index].dailyOrderPosition = notice.original.dailyOrderPosition
        tasks[index].recurrence = notice.original.recurrence
        pendingMove = nil
        persist()
    }
}

private extension TaskItem {
    func deadline(on day: Date, calendar: Calendar) -> Date? {
        guard let deadline, !isDueAllDay else { return Self.encodedAllDayDeadline(for: day, calendar: calendar) }
        let time = calendar.dateComponents([.hour, .minute, .second], from: deadline)
        return calendar.date(
            bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0, of: day
        )
    }

    func hasSamePlace(as other: Self) -> Bool {
        deadline == other.deadline && isDueAllDay == other.isDueAllDay && recurrence == other.recurrence
            && dailyOrderPosition == other.dailyOrderPosition
    }
}
