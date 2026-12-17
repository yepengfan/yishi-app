import Foundation

public struct PlanningListGroups<Item: Sendable>: Sendable {
    public let today: [Item]
    public let undated: [Item]
    public let later: [Item]
    public var main: [Item] { today + undated }

    let automaticMain: [Item]
    let hasManualTodayOrder: Bool
}

/// The visible Tasks list, preserving priority order in the main group and due order in Later.
public struct PlanningTaskGroups: Sendable {
    public let main: [TaskItem]
    public let today: [TaskItem]
    public let undated: [TaskItem]
    public let hasManualTodayOrder: Bool
    public let later: [TaskItem]

    public init(tasks: [TaskItem], now: Date, calendar: Calendar, timeZone: TimeZone) {
        var calendar = calendar
        calendar.timeZone = timeZone
        let groups = Self.partition(
            tasks.filter(\.isOpenForPlanning), now: now, calendar: calendar,
            deadline: { $0.displayDeadline(calendar: calendar) }, position: \.dailyOrderPosition
        )
        main = groups.automaticMain
        today = groups.today
        undated = groups.undated
        later = groups.later
        hasManualTodayOrder = groups.hasManualTodayOrder
    }

    static func partition<Item: Sendable>(
        _ items: [Item], now: Date, calendar: Calendar,
        deadline: (Item) -> Date?, position: (Item) -> DailyTaskOrderPosition?
    ) -> PlanningListGroups<Item> {
        let startOfToday = calendar.startOfDay(for: now)
        let day = DailyTaskOrderPosition.civilDay(for: now, timeZone: calendar.timeZone)
        var main: [Item] = []
        var undated: [Item] = []
        var manual: [(task: Item, index: Int)] = []
        var automatic: [Item] = []
        var future: [(task: Item, due: Date)] = []
        for task in items {
            guard let due = deadline(task) else {
                main.append(task)
                undated.append(task)
                continue
            }
            if calendar.startOfDay(for: due) > startOfToday {
                future.append((task, due))
                continue
            }
            main.append(task)
            if let position = position(task), position.day == day {
                manual.append((task, position.index))
            } else {
                automatic.append(task)
            }
        }
        return PlanningListGroups(
            today: manual.sorted { $0.index < $1.index }.map(\.task) + automatic,
            undated: undated, later: future.sorted { $0.due < $1.due }.map(\.task),
            automaticMain: main, hasManualTodayOrder: !manual.isEmpty
        )
    }
}
