import Foundation

/// The tasks under one day on the Later or the Completed page.
public struct TaskDay<Item: Sendable>: Identifiable, Sendable {
    public let day: Date
    public private(set) var tasks: [Item]

    public var id: Date { day }

    /// Puts tasks that are sorted by date under their days.
    static func group(_ items: some Sequence<(item: Item, date: Date)>, calendar: Calendar) -> [Self] {
        var days: [Self] = []
        var interval: DateInterval?
        for (item, date) in items {
            // An interval contains its end, which is already the next day.
            if let interval, date >= interval.start, date < interval.end {
                days[days.count - 1].tasks.append(item)
            } else {
                interval = calendar.dateInterval(of: .day, for: date)
                days.append(Self(day: interval?.start ?? date, tasks: [item]))
            }
        }
        return days
    }
}

extension TaskItem {
    func matches(search: String) -> Bool {
        let search = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return search.isEmpty || title.localizedStandardContains(search)
    }
}

extension PomodoroEngine {
    /// The open tasks of later days whose title contains the search text, by day, the nearest first. Inside a day
    /// they keep the order of Later, where tasks without a time come first.
    public func laterTaskDays(
        matching search: String = "", at now: Date, calendar: Calendar
    ) -> [TaskDay<PlannedTaskEvaluation>] {
        let plan = rankedPlan(at: now)
        let evaluations = Dictionary(uniqueKeysWithValues: plan.map { ($0.id, $0) })
        let later = planningTaskGroups(for: plan, at: now, calendar: calendar).later
        return TaskDay.group(later.compactMap { task in
            guard task.matches(search: search), let due = task.displayDeadline(calendar: calendar),
                  let evaluation = evaluations[task.id] else { return nil }
            return (evaluation, due)
        }, calendar: calendar)
    }

    /// Whether an open task stands in Later.
    public func isTaskInLater(_ id: UUID, at now: Date, calendar: Calendar) -> Bool {
        !PlanningTaskGroups(
            tasks: tasks.filter { $0.id == id }, now: now, calendar: calendar, timeZone: calendar.timeZone
        ).later.isEmpty
    }
}
