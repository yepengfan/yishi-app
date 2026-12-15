#if DEBUG
import Foundation
import YishiCore
import YishiUI

extension YishiAppEntry {
    static func makeScheduleDemoLaunchState(from args: [String]) -> LaunchState {
        let now = Calendar.current.date(bySettingHour: 10, minute: 45, second: 0, of: Date()) ?? Date()
        let snapshot = scheduleSnapshot(now: now)
        let store = InMemoryFocusStore(initialSnapshot: snapshot)
        let startedAt = now.addingTimeInterval(-12 * 60)
        let settings = FocusSettings(endBehavior: .keepCounting)
        let startingEngine = PomodoroEngine(clock: ManualFocusClock(initialDate: startedAt), store: store, settings: settings)
        if let task = startingEngine.selectedTask { startingEngine.launchFocus(on: task.id) }
        // Keep presentation stable while XCUITest waits for the Mac event loop to idle.
        let clock: any FocusClock = if args.contains("--mac-ui-test") {
            ManualFocusClock(initialDate: now)
        } else {
            AcceleratedFocusClock(start: now, rate: 1)
        }
        let engine = PomodoroEngine(clock: clock, store: store, settings: settings)
        return LaunchState(
            engine: engine,
            reminders: nil,
            calendarController: CalendarTimelineController(
                providers: [DebugScheduleCalendarProvider(now: now)], isDemoMode: true
            ),
            cloudSync: nil,
            initialTab: args.contains("--demo-tab=schedule") ? .schedule : .tasks,
            initialTimerPresented: false,
            demoInspectOffsetMinutes: nil,
            demoOpenCalendarSheet: false,
            demoOpenQueueDetail: false,
            demoScrollToCandidates: false
        )
    }

    private static func scheduleSnapshot(now: Date) -> FocusStoreSnapshot {
        var snapshot = FocusSeedData.makeInitialSnapshot(now: now)
        let tasks = snapshot.tasks
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        snapshot.sessions = [
            scheduleDemoSession(task: tasks[0], end: now.addingTimeInterval(-25 * 60), minutes: 25),
            scheduleDemoSession(task: tasks[1], end: now.addingTimeInterval(-13 * 60), minutes: 12),
            scheduleDemoSession(task: tasks[0], end: yesterday.addingTimeInterval(3 * 60), minutes: 40)
        ]
        return snapshot
    }

    private static func scheduleDemoSession(task: TaskItem, end: Date, minutes: Double) -> FocusSession {
        FocusSession(
            taskID: task.id, taskTitle: task.title, startedAt: end.addingTimeInterval(-minutes * 60), endedAt: end,
            plannedSeconds: 25 * 60, actualSeconds: minutes * 60, outcome: minutes < 25 ? .interrupted : .completed
        )
    }
}
#endif
