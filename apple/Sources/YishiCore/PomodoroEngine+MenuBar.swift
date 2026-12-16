import Foundation

public struct MenuBarDueTask: Equatable, Sendable {
    public let task: TaskItem
    public let dueDate: Date
    public let isOverdue: Bool
}

public struct MenuBarTaskSelection: Sendable {
    public let next: MenuBarDueTask?
    public let remaining: [MenuBarDueTask]
    public let todayCount: Int
}

extension PomodoroEngine {
    public func menuBarTaskSelection(calendar: Calendar) -> MenuBarTaskSelection {
        let due = menuBarDueTasks(calendar: calendar)
        guard !due.isEmpty else { return MenuBarTaskSelection(next: nil, remaining: [], todayCount: 0) }
        guard phase == .ready else {
            return MenuBarTaskSelection(
                next: nil, remaining: due.filter { presentedTimerTarget != .task($0.task.id) }, todayCount: due.count
            )
        }
        let dueIDs = Set(due.map(\.task.id))
        let nextID = rankedPlan().first { dueIDs.contains($0.id) }?.id
        return MenuBarTaskSelection(
            next: due.first { $0.task.id == nextID },
            remaining: due.filter { $0.task.id != nextID },
            todayCount: due.count
        )
    }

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
