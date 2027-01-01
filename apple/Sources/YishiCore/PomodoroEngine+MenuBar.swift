import Foundation

public struct MenuBarDueTask: Equatable, Sendable {
    public let evaluation: PlannedTaskEvaluation
    public let dueDate: Date?
    public let isOverdue: Bool

    public var task: TaskItem { evaluation.task }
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
        let groups = planningTaskGroups(for: plan, at: now, calendar: calendar)
        let rows = menuBarEntries(for: groups.today, in: plan, at: now, calendar: calendar)
        guard phase == .ready else {
            return MenuBarTaskSelection(
                next: nil, remaining: rows.filter { presentedTimerTarget != .task($0.task.id) }, todayCount: rows.count
            )
        }
        let resumed = menuBarEntries(for: groups.resumeTask.map { [$0] } ?? [], in: plan, at: now, calendar: calendar)
        return MenuBarTaskSelection(
            next: rows.first ?? resumed.first,
            remaining: Array(rows.dropFirst()),
            todayCount: rows.count
        )
    }

    public func menuBarDueTasks(calendar: Calendar) -> [MenuBarDueTask] {
        let now = currentDate
        let plan = rankedPlan(at: now)
        let groups = planningTaskGroups(for: plan, at: now, calendar: calendar)
        return menuBarEntries(for: groups.today, in: plan, at: now, calendar: calendar)
    }

    private func menuBarEntries(
        for tasks: [TaskItem], in plan: [PlannedTaskEvaluation], at now: Date, calendar: Calendar
    ) -> [MenuBarDueTask] {
        let evaluations = Dictionary(uniqueKeysWithValues: plan.map { ($0.id, $0) })
        let today = calendar.startOfDay(for: now)
        return tasks.compactMap { evaluations[$0.id] }.map { evaluation in
            let dueDate = evaluation.task.displayDeadline(calendar: calendar)
            return MenuBarDueTask(
                evaluation: evaluation, dueDate: dueDate, isOverdue: dueDate.map { $0 < today } ?? false
            )
        }
    }

    @discardableResult
    public func startMenuBarTimer(for taskID: UUID, replacingActive: Bool = false) -> TimerOpenResult {
        startTimer(for: .task(taskID), replacingActive: replacingActive)
    }
}
