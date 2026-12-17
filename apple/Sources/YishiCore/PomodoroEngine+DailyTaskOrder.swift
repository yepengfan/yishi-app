import Foundation

struct DailyTaskOrderPosition: Codable, Hashable, Sendable {
    let day: Date
    let index: Int
    // Give every participating task a new revision, including items whose index stayed the same.
    let orderID: UUID

    static func civilDay(for date: Date, timeZone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return TaskItem.encodedAllDayDeadline(for: date, calendar: calendar)
    }
}

extension PomodoroEngine {
    /// Saves a complete permutation of the open tasks due today or overdue.
    @discardableResult
    public func setTodayTaskOrder(_ taskIDs: [UUID], calendar: Calendar = .current) -> Bool {
        let now = currentDate
        let current = PlanningTaskGroups(
            tasks: planningListOrder(for: rankedPlan(at: now)), now: now, calendar: calendar, timeZone: calendar.timeZone
        ).today.map(\.id)
        guard current != taskIDs, current.count == taskIDs.count, Set(current) == Set(taskIDs) else { return false }

        let positions = Dictionary(uniqueKeysWithValues: zip(taskIDs, taskIDs.indices))
        let day = DailyTaskOrderPosition.civilDay(for: now, timeZone: calendar.timeZone)
        let orderID = UUID()
        for index in tasks.indices {
            if let position = positions[tasks[index].id] {
                tasks[index].dailyOrderPosition = DailyTaskOrderPosition(day: day, index: position, orderID: orderID)
            }
        }
        persist()
        return true
    }

    public func restoreAutomaticTodayTaskOrder(calendar: Calendar = .current) {
        let day = DailyTaskOrderPosition.civilDay(for: currentDate, timeZone: calendar.timeZone)
        let ordered = tasks.indices.filter { tasks[$0].dailyOrderPosition?.day == day }
        guard !ordered.isEmpty else { return }
        for index in ordered { tasks[index].dailyOrderPosition = nil }
        persist()
    }
}
