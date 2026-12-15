import Foundation

/// The visible Tasks list, preserving priority order in the main group and due order in Later.
public struct PlanningTaskGroups: Sendable {
    public let main: [TaskItem]
    public let later: [TaskItem]

    public init(tasks: [TaskItem], now: Date, calendar: Calendar, timeZone: TimeZone) {
        var calendar = calendar
        calendar.timeZone = timeZone
        let groups = Self.partition(tasks.filter(\.isOpenForPlanning), now: now, calendar: calendar) {
            $0.displayDeadline(calendar: calendar)
        }
        self.main = groups.main
        self.later = groups.later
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
