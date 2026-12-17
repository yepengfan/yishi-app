import Foundation

public struct MenuBarDueTask: Equatable, Sendable {
    public let task: TaskItem
    public let dueDate: Date?
    public let isOverdue: Bool
}

public struct MenuBarTaskSelection: Sendable {
    public let next: MenuBarDueTask?
    public let remaining: [MenuBarDueTask]
    public let todayCount: Int
}

extension PomodoroEngine {
    public func menuBarTaskSelection(calendar: Calendar) -> MenuBarTaskSelection {
        let now = currentDate
        let groups = planningTaskGroups(for: rankedPlan(at: now), at: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let rows = groups.today.map { menuBarEntry(for: $0, today: today, calendar: calendar) }
        guard phase == .ready else {
            return MenuBarTaskSelection(
                next: nil, remaining: rows.filter { presentedTimerTarget != .task($0.task.id) }, todayCount: rows.count
            )
        }
        let next = rows.first ?? groups.resumeTask.map { menuBarEntry(for: $0, today: today, calendar: calendar) }
        return MenuBarTaskSelection(
            next: next,
            remaining: Array(rows.dropFirst()),
            todayCount: rows.count
        )
    }

    public func menuBarDueTasks(calendar: Calendar) -> [MenuBarDueTask] {
        let now = currentDate
        let groups = planningTaskGroups(for: rankedPlan(at: now), at: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        return groups.today.map { menuBarEntry(for: $0, today: today, calendar: calendar) }
    }

    private func menuBarEntry(for task: TaskItem, today: Date, calendar: Calendar) -> MenuBarDueTask {
        let dueDate = task.displayDeadline(calendar: calendar)
        return MenuBarDueTask(task: task, dueDate: dueDate, isOverdue: dueDate.map { $0 < today } ?? false)
    }

    @discardableResult
    public func startMenuBarTimer(for taskID: UUID, replacingActive: Bool = false) -> TimerOpenResult {
        let result = openTimer(for: .task(taskID), replacingActive: replacingActive)
        if result == .opened { startFocus() }
        return result
    }
}
