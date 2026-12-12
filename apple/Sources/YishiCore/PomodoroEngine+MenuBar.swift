import Foundation

public struct MenuBarDueTask: Sendable {
    public let task: TaskItem
    public let dueDate: Date
    public let isOverdue: Bool
}

extension PomodoroEngine {
    public func menuBarDueTasks(calendar: Calendar) -> [MenuBarDueTask] {
        let today = calendar.startOfDay(for: currentDate)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return [] }
        return tasks.compactMap { task -> MenuBarDueTask? in
            guard task.isOpenForPlanning,
                  let dueDate = task.displayDeadline(calendar: calendar), dueDate < tomorrow else { return nil }
            return MenuBarDueTask(task: task, dueDate: dueDate, isOverdue: dueDate < today)
        }.sorted { lhs, rhs in
            // Sort all-day tasks after timed tasks on the same civil day.
            let left = calendar.startOfDay(for: lhs.dueDate)
            let right = calendar.startOfDay(for: rhs.dueDate)
            if left != right { return left < right }
            if lhs.task.isDueAllDay != rhs.task.isDueAllDay { return !lhs.task.isDueAllDay }
            if lhs.dueDate != rhs.dueDate { return lhs.dueDate < rhs.dueDate }
            return (lhs.task.createdAt, lhs.task.id.uuidString) < (rhs.task.createdAt, rhs.task.id.uuidString)
        }
    }

    @discardableResult
    public func startMenuBarTimer(for taskID: UUID, replacingActive: Bool = false) -> TimerOpenResult {
        let result = openTimer(for: .task(taskID), replacingActive: replacingActive)
        if result == .opened { startFocus() }
        return result
    }
}
