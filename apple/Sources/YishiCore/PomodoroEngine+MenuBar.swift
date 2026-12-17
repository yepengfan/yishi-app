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
        let now = currentDate
        let plan = rankedPlan(at: now)
        let due = menuBarDueTasks(plan: plan, at: now, calendar: calendar)
        guard !due.isEmpty else { return MenuBarTaskSelection(next: nil, remaining: [], todayCount: 0) }
        guard phase == .ready else {
            return MenuBarTaskSelection(
                next: nil, remaining: due.filter { presentedTimerTarget != .task($0.task.id) }, todayCount: due.count
            )
        }
        let dueIDs = Set(due.map(\.task.id))
        let nextID = plan.first { dueIDs.contains($0.id) }?.id
        return MenuBarTaskSelection(
            next: due.first { $0.task.id == nextID },
            remaining: due.filter { $0.task.id != nextID },
            todayCount: due.count
        )
    }

    public func menuBarDueTasks(calendar: Calendar) -> [MenuBarDueTask] {
        let now = currentDate
        return menuBarDueTasks(plan: rankedPlan(at: now), at: now, calendar: calendar)
    }

    private func menuBarDueTasks(
        plan: [PlannedTaskEvaluation], at now: Date, calendar: Calendar
    ) -> [MenuBarDueTask] {
        let today = calendar.startOfDay(for: now)
        let groups = PlanningTaskGroups(
            tasks: planningListOrder(for: plan), now: now, calendar: calendar, timeZone: calendar.timeZone
        )
        return groups.today.compactMap { task in
            guard let dueDate = task.displayDeadline(calendar: calendar) else { return nil }
            return MenuBarDueTask(task: task, dueDate: dueDate, isOverdue: dueDate < today)
        }
    }

    @discardableResult
    public func startMenuBarTimer(for taskID: UUID, replacingActive: Bool = false) -> TimerOpenResult {
        let result = openTimer(for: .task(taskID), replacingActive: replacingActive)
        if result == .opened { startFocus() }
        return result
    }
}
