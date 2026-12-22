import Foundation

public struct PlanningListGroups<Item: Sendable>: Sendable {
    public let today: [Item]
    public let undated: [Item]
    public let later: [Item]
    /// The list order. Its first task is Next #1, so every next marker reads it.
    public var main: [Item] { today + undated }

    let hasManualTodayOrder: Bool
    let resumeTask: Item?
}

extension PlanningListGroups where Item: Identifiable, Item.ID == UUID {
    func prioritizingResume(_ id: UUID?, isUrgent: (Item) -> Bool) -> Self {
        guard !hasManualTodayOrder, let id, let candidate = main.first(where: { $0.id == id }) else { return self }
        let restUndated = undated.filter { $0.id != id }
        let prioritizedToday: [Item]
        if today.isEmpty {
            prioritizedToday = []
        } else {
            let urgent = today.filter(isUrgent)
            let urgentIDs = Set(urgent.map(\.id))
            let remaining = today.filter { $0.id != id && !urgentIDs.contains($0.id) }
            prioritizedToday = urgent + (urgentIDs.contains(id) ? [] : [candidate]) + remaining
        }
        return Self(
            today: prioritizedToday, undated: today.isEmpty ? [candidate] + restUndated : restUndated, later: later,
            hasManualTodayOrder: hasManualTodayOrder, resumeTask: candidate
        )
    }
}

/// The visible Tasks list, preserving priority order in the main group and due order in Later.
public struct PlanningTaskGroups: Sendable {
    public let today: [TaskItem]
    public let undated: [TaskItem]
    public let hasManualTodayOrder: Bool
    public let later: [TaskItem]
    let resumeTask: TaskItem?
    /// The list order. Its first task is Next #1, so every next marker reads it.
    public var main: [TaskItem] { today + undated }

    public init(tasks: [TaskItem], now: Date, calendar: Calendar, timeZone: TimeZone) {
        var calendar = calendar
        calendar.timeZone = timeZone
        self.init(tasks: tasks, now: now, calendar: calendar, resumeTaskID: nil, urgentIDs: [])
    }

    init(tasks: [TaskItem], now: Date, calendar: Calendar, resumeTaskID: UUID?, urgentIDs: Set<UUID>) {
        let groups = Self.partition(
            tasks.filter(\.isOpenForPlanning), now: now, calendar: calendar,
            deadline: { $0.displayDeadline(calendar: calendar) }, position: \.dailyOrderPosition
        ).prioritizingResume(resumeTaskID) { urgentIDs.contains($0.id) }
        today = groups.today
        undated = groups.undated
        later = groups.later
        hasManualTodayOrder = groups.hasManualTodayOrder
        resumeTask = groups.resumeTask
    }

    static func partition<Item: Sendable>(
        _ items: [Item], now: Date, calendar: Calendar,
        deadline: (Item) -> Date?, position: (Item) -> DailyTaskOrderPosition?
    ) -> PlanningListGroups<Item> {
        let startOfToday = calendar.startOfDay(for: now)
        let day = DailyTaskOrderPosition.civilDay(for: now, timeZone: calendar.timeZone)
        var undated: [Item] = []
        var manual: [(task: Item, index: Int)] = []
        var automatic: [Item] = []
        var future: [(task: Item, due: Date)] = []
        for task in items {
            guard let due = deadline(task) else {
                undated.append(task)
                continue
            }
            if calendar.startOfDay(for: due) > startOfToday {
                future.append((task, due))
                continue
            }
            if let position = position(task), position.day == day {
                manual.append((task, position.index))
            } else {
                automatic.append(task)
            }
        }
        return PlanningListGroups(
            today: manual.sorted { $0.index < $1.index }.map(\.task) + automatic,
            undated: undated, later: future.sorted { $0.due < $1.due }.map(\.task),
            hasManualTodayOrder: !manual.isEmpty, resumeTask: nil
        )
    }
}
