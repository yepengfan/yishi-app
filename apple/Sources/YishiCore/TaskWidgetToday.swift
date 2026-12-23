import Foundation

/// The Today widget's tasks: the open Today group in Tasks page order, then the tasks finished that day.
public struct TodayWidgetTasks: Sendable {
    public let open: [TaskWidgetItem]
    public let done: [TaskWidgetSnapshot.DoneTask]
    public var total: Int { open.count + done.count }
}

extension TaskWidgetSnapshot {
    /// Recent timer records. The widget projects them with the Schedule page's own day model.
    struct FocusRecord: Codable, Equatable, Sendable {
        let sessions: [FocusSession]
        let active: ActiveSessionContext?
        /// When an automatic break ends the running block without an app write.
        let activeEndsAt: Date?
    }

    public struct DoneTask: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public let title: String
        public let effort: [EffortPip.Kind]
        let completedAt: Date
    }

    /// Covers the longest civil day plus a time zone change. The day projection does the exact clipping.
    static let recentInterval: TimeInterval = 48 * 3_600

    public func scheduleDay(at date: Date, calendar: Calendar) -> ScheduleDay {
        var sessions = focusRecord?.sessions ?? []
        var active = focusRecord?.active
        if let running = active, let end = focusRecord?.activeEndsAt, end <= date {
            sessions.append(running.recorded(endingAt: end, outcome: .completed))
            active = nil
        }
        return ScheduleDay(
            day: date, now: date, calendar: calendar, events: [], sessions: sessions, activeSession: active
        )
    }

    public func todayTasks(at date: Date, calendar: Calendar) -> TodayWidgetTasks {
        TodayWidgetTasks(
            open: taskGroups(at: date, calendar: calendar).today,
            done: (recentlyDone ?? []).filter { calendar.isDate($0.completedAt, inSameDayAs: date) }
        )
    }

    /// One timeline carries the now line to midnight, so it needs no extra reloads from WidgetKit's daily budget.
    public func todayRefreshDates(after date: Date, calendar: Calendar) -> [Date] {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return [] }
        var dates = Set(refreshDates(after: date, calendar: calendar))
        dates.formUnion(stride(from: day.start, to: day.end, by: 15 * 60))
        if let active = focusRecord?.active, active.lastResumedAt != nil,
           date < (focusRecord?.activeEndsAt ?? .distantFuture) {
            dates.formUnion((1...12).map { date.addingTimeInterval(Double($0) * 5 * 60) })
            if let end = active.countdownEnd { dates.insert(end) }
        }
        return dates.filter { $0 > date && $0 <= day.end }.sorted()
    }
}

extension PomodoroEngine {
    var widgetFocusRecord: TaskWidgetSnapshot.FocusRecord {
        let cutoff = currentDate.addingTimeInterval(-TaskWidgetSnapshot.recentInterval)
        return TaskWidgetSnapshot.FocusRecord(
            sessions: sessions.filter { $0.endedAt > cutoff }, active: activeSession, activeEndsAt: scheduledBreak?.startedAt
        )
    }

    var widgetRecentlyDone: [TaskWidgetSnapshot.DoneTask] {
        let now = currentDate
        let cutoff = now.addingTimeInterval(-TaskWidgetSnapshot.recentInterval)
        return completedTasksSortedByRecency.compactMap { task in
            guard let completedAt = task.completedAt, completedAt > cutoff else { return nil }
            return TaskWidgetSnapshot.DoneTask(
                id: task.id, title: task.title, effort: effortPips(for: task, at: now).map(\.kind), completedAt: completedAt
            )
        }
    }
}
