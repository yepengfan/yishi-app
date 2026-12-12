import Foundation

/// The visible Tasks list, preserving priority order in the main group and due order in Later.
public struct PlanningTaskGroups: Sendable {
    public let main: [TaskItem]
    public let later: [TaskItem]

    public init(tasks: [TaskItem], now: Date, calendar: Calendar, timeZone: TimeZone) {
        var calendar = calendar
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: now)
        var main: [TaskItem] = []
        var future: [(task: TaskItem, due: Date)] = []
        for task in tasks where task.isOpenForPlanning {
            if let due = task.displayDeadline(calendar: calendar), calendar.startOfDay(for: due) > today {
                future.append((task, due))
            } else {
                main.append(task)
            }
        }
        self.main = main
        self.later = future.sorted { $0.due < $1.due }.map(\.task)
    }
}
