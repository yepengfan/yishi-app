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
        let current = planningTaskGroups(for: rankedPlan(at: now), at: now, calendar: calendar)
            .today.filter { $0.deadline != nil }.map(\.id)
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

extension PomodoroEngine {
    /// Moves Today tasks into the slot before `destination`, or to the end of Today when it is nil.
    /// Rows that cannot be ordered manually keep their visible slot and only anchor the drop position.
    @discardableResult
    public func moveTodayTasks(_ sources: [UUID], before destination: UUID?, calendar: Calendar = .current) -> Bool {
        let now = currentDate
        let visible = planningTaskGroups(for: rankedPlan(at: now), at: now, calendar: calendar).today
        let orderable = Set(visible.filter { $0.deadline != nil }.map(\.id))
        let moving = visible.map(\.id).filter { orderable.contains($0) && sources.contains($0) }
        guard !moving.isEmpty else { return false }

        let visibleIDs = visible.map(\.id)
        var remaining = visibleIDs.filter { !moving.contains($0) }
        let anchor = destination.flatMap { destination in
            visibleIDs.firstIndex(of: destination).flatMap { index in
                visibleIDs[index...].first { !moving.contains($0) }
            }
        }
        let insertion = anchor.flatMap { remaining.firstIndex(of: $0) } ?? remaining.endIndex
        remaining.insert(contentsOf: moving, at: insertion)
        return setTodayTaskOrder(remaining.filter(orderable.contains), calendar: calendar)
    }
}
