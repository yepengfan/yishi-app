import Foundation

/// The visible Tasks list, preserving priority order in the main group and due order in Later.
public struct PlanningTaskGroups: Sendable {
    public let main: [TaskItem]
    public let today: [TaskItem]
    public let hasManualTodayOrder: Bool
    public let later: [TaskItem]

    public init(tasks: [TaskItem], now: Date, calendar: Calendar, timeZone: TimeZone) {
        var calendar = calendar
        calendar.timeZone = timeZone
        let startOfToday = calendar.startOfDay(for: now)
        let day = DailyTaskOrderPosition.civilDay(for: now, timeZone: timeZone)
        var main: [TaskItem] = []
        var manual: [(task: TaskItem, index: Int)] = []
        var automatic: [TaskItem] = []
        var future: [(task: TaskItem, due: Date)] = []
        for task in tasks where task.isOpenForPlanning {
            let due = task.displayDeadline(calendar: calendar)
            let startOfDueDay = due.map { calendar.startOfDay(for: $0) }
            if let due, let startOfDueDay, startOfDueDay > startOfToday {
                future.append((task, due))
            } else {
                main.append(task)
            }
            guard startOfDueDay == startOfToday else { continue }
            if let position = task.dailyOrderPosition, position.day == day {
                manual.append((task, position.index))
            } else {
                automatic.append(task)
            }
        }
        self.main = main
        self.today = manual.sorted { $0.index < $1.index }.map(\.task) + automatic
        self.hasManualTodayOrder = !manual.isEmpty
        self.later = future.sorted { $0.due < $1.due }.map(\.task)
    }

    static func partition<Item>(_ items: [Item], now: Date, calendar: Calendar, deadline: (Item) -> Date?)
        -> (main: [Item], later: [Item]) {
        let today = calendar.startOfDay(for: now)
        var main: [Item] = []
        var future: [(task: Item, due: Date)] = []
        for task in items {
            if let due = deadline(task), calendar.startOfDay(for: due) > today {
                future.append((task, due))
            } else {
                main.append(task)
            }
        }
        return (main, future.sorted { $0.due < $1.due }.map(\.task))
    }
}
