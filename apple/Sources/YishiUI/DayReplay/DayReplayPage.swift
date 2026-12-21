import SwiftUI
import YishiCore

/// An ended day picked on the Schedule page, in the calendar that defined it there.
struct ReplayedDay: Hashable {
    let interval: DateInterval
    let calendar: Calendar
}

/// Feeds the replay from the same records, calendars and filters as the Schedule page.
struct DayReplayPage: View {
    let day: ReplayedDay
    let engine: PomodoroEngine
    let state: ScheduleScreenState
    /// The days Schedule keeps loaded, so its neighboring pages are still there on return.
    let loadRange: DateInterval

    var body: some View {
        // The real time matters: a session that is still running is projected up to now.
        let now = max(engine.currentDate, day.interval.end)
        let schedule = state.projection(day.interval, now: now, calendar: day.calendar, engine: engine)
        if let replay = DayReplay(day: schedule, sleep: engine.settings.sleep, calendar: day.calendar) {
            DayReplayScreen(replay: replay, quadrants: quadrants(of: schedule, now: now))
                .modifier(ScheduleCalendarLoading(state: state, range: loadRange))
        }
    }

    /// Today's quadrant of each task. Deleted tasks have none.
    private func quadrants(of schedule: ScheduleDay, now: Date) -> [UUID: EisenhowerQuadrant] {
        let worked = Set(schedule.focus.map(\.taskID))
        return Dictionary(uniqueKeysWithValues: engine.tasks.filter { worked.contains($0.id) }.map { task in
            let evaluation = PlanningEngine.evaluateSingle(
                task: task, allTasks: engine.tasks, sessions: engine.sessions, now: now
            )
            return (task.id, evaluation.quadrant)
        })
    }
}

/// Pushes the replay. The Mac inspector shows the same Schedule view outside the navigation stack.
struct ReplayDestination<Page: View>: ViewModifier {
    let isEnabled: Bool
    @Binding var day: ReplayedDay?
    @ViewBuilder let page: (ReplayedDay) -> Page

    func body(content: Content) -> some View {
        if isEnabled {
            content.navigationDestination(item: $day, destination: page)
        } else {
            content
        }
    }
}
