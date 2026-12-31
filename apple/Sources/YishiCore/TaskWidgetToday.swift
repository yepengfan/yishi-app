import Foundation

/// The Today widget's tasks: the open Today group in Tasks page order, and how many tasks were finished that day.
public struct TodayWidgetTasks: Sendable {
    public let open: [TaskWidgetItem]
    public let doneCount: Int
    /// Takes the place of the list once today had tasks and none of them is open.
    public let allDone: AllDone?
    public var total: Int { open.count + doneCount }

    public struct AllDone: Equatable, Sendable {
        public let dayPart: DayPart
        /// A timer can still run, for example for a task of another day. Then it is not the moment to rest.
        public let invitesToRest: Bool

        public enum DayPart: String, CaseIterable, Sendable {
            case morning, afternoon, evening, night

            init(at date: Date, calendar: Calendar) {
                self = switch calendar.component(.hour, from: date) {
                case 5..<12: .morning
                case 12..<17: .afternoon
                case 17..<21: .evening
                default: .night
                }
            }
        }
    }
}

extension TaskWidgetSnapshot {
    /// Recent timer records. The widget projects them with the Schedule page's own day model.
    struct FocusRecord: Codable, Equatable, Sendable {
        let sessions: [FocusSession]
        let active: ActiveSessionContext?
        /// When an automatic break ends the running block without an app write.
        let activeEndsAt: Date?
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
        let open = taskGroups(at: date, calendar: calendar).today
        let doneCount = completedCount(on: date, calendar: calendar)
        let isAllDone = open.isEmpty && doneCount > 0
        return TodayWidgetTasks(
            open: open, doneCount: doneCount,
            allDone: isAllDone
                ? .init(dayPart: .init(at: date, calendar: calendar), invitesToRest: focus(at: date) == nil) : nil
        )
    }

    /// One timeline carries the now line and the all-done picture to midnight, so they need no extra reloads from
    /// WidgetKit's daily budget.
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
}
