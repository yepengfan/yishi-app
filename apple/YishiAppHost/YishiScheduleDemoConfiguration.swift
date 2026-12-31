#if DEBUG
#if os(iOS) && targetEnvironment(simulator)
import CoreLocation
import EventKit
#endif
import Foundation
import YishiCore
import YishiUI

extension YishiAppEntry {
    static func makeScheduleDemoLaunchState(from args: [String]) -> LaunchState {
        if args.contains("--demo-schedule-forgotten") { return makeForgottenTimerLaunchState(from: args) }
        let markerOverlap = args.contains("--demo-schedule-marker-overlap")
        let reference = Date()
        let now = if args.contains("--demo-schedule-system-event") {
            reference
        } else {
            Calendar.current.date(bySettingHour: markerOverlap ? 19 : 10, minute: markerOverlap ? 4 : 45,
                                  second: 0, of: reference) ?? reference
        }
        var snapshot = scheduleSnapshot(now: now, replaysYesterday: args.contains("--demo-replay"))
        if args.contains("--demo-schedule-midnight") { addMidnightSession(to: &snapshot, now: now) }
        let store = InMemoryFocusStore(initialSnapshot: snapshot)
        let startedAt = now.addingTimeInterval(-12 * 60)
        let settings = FocusSettings(endBehavior: .keepCounting)
        let startingEngine = PomodoroEngine(clock: ManualFocusClock(initialDate: startedAt), store: store, settings: settings)
        if let task = startingEngine.selectedTask { startingEngine.launchFocus(on: task.id) }
        // Keep presentation stable while XCUITest waits for the Mac event loop to idle.
        let clock: any FocusClock = if args.contains("--mac-ui-test") || markerOverlap {
            ManualFocusClock(initialDate: now)
        } else {
            AcceleratedFocusClock(start: now, rate: 1)
        }
        let engine = PomodoroEngine(clock: clock, store: store, settings: settings)
        return LaunchState(
            engine: engine,
            reminders: nil,
            calendarController: scheduleDemoCalendar(args: args, now: now, markerOverlap: markerOverlap),
            cloudSync: nil,
            initialTab: args.contains("--demo-tab=schedule") ? .schedule : .tasks,
            initialTimerPresented: false,
            demoInspectOffsetMinutes: nil,
            demoOpenCalendarSheet: false,
            demoOpenQueueDetail: false,
            demoScrollToCandidates: false
        )
    }

    /// 16:45 on a day with a 50-minute timer that has counted since 13:00, or its record.
    private static func makeForgottenTimerLaunchState(from args: [String]) -> LaunchState {
        let today = Calendar.current.startOfDay(for: Date())
        func time(_ minutes: Double) -> Date { today.addingTimeInterval(minutes * 60) }
        let now = time(1005)
        var snapshot = FocusSeedData.makeInitialSnapshot(now: now)
        let tasks = snapshot.tasks
        snapshot.sessions = [
            scheduleDemoSession(task: tasks[1], end: time(595), minutes: 25),
            FocusSession(
                taskID: tasks[2].id, taskTitle: tasks[2].title, startedAt: time(630), endedAt: time(680),
                plannedSeconds: 3000, actualSeconds: 3000, outcome: .completed
            )
        ]
        let queue = args.contains("--demo-forgotten-queue")
        if queue {
            snapshot.queues = snapshot.queues.filter { $0.id == DebugQueueSeedData.readingQueueID }
        }
        let settings = FocusSettings(focusMinutes: 50, endBehavior: .keepCounting)
        let store = InMemoryFocusStore(initialSnapshot: snapshot)
        let starting = PomodoroEngine(clock: ManualFocusClock(initialDate: time(780)), store: store, settings: settings)
        starting.selectDuration(minutes: 50)
        if queue {
            starting.launchFocus(onQueueID: DebugQueueSeedData.readingQueueID)
        } else {
            starting.launchFocus(on: tasks[0].id)
        }
        if args.contains("--demo-forgotten-recorded") {
            let stopping = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: store, settings: settings)
            stopping.stopFocusSession()
        }
        let clock: any FocusClock = args.contains("--mac-ui-test")
            ? ManualFocusClock(initialDate: now) : AcceleratedFocusClock(start: now, rate: 1)
        let engine = PomodoroEngine(clock: clock, store: store, settings: settings)
        return LaunchState(
            engine: engine, reminders: nil,
            calendarController: scheduleDemoCalendar(args: args, now: now, markerOverlap: false), cloudSync: nil,
            initialTab: args.contains("--demo-tab=schedule") ? .schedule : parseDemoTab(from: args),
            initialTimerPresented: args.contains("--demo-tab=focus"), demoInspectOffsetMinutes: nil,
            demoOpenCalendarSheet: false, demoOpenQueueDetail: false, demoScrollToCandidates: false
        )
    }

    private static func scheduleDemoCalendar(args: [String], now: Date, markerOverlap: Bool) -> CalendarTimelineController {
        #if os(iOS) && targetEnvironment(simulator)
        if args.contains("--demo-schedule-system-event") {
            let store = EKEventStore()
            Task { @MainActor in
                guard (try? await store.requestFullAccessToEvents()) == true,
                      let calendar = store.calendars(for: .event).first(where: { $0.source.sourceType == .local }) else {
                    return
                }
                let title = "Schedule Event Fixture"
                let nearby = store.predicateForEvents(withStart: now.addingTimeInterval(-3600),
                                                      end: now.addingTimeInterval(3600), calendars: [calendar])
                guard !store.events(matching: nearby).contains(where: { $0.title == title }) else { return }
                let event = EKEvent(eventStore: store)
                event.calendar = calendar
                event.title = title
                event.startDate = now.addingTimeInterval(-4 * 60)
                event.endDate = now.addingTimeInterval(40 * 60)
                event.location = "100 Demo Street"
                let location = EKStructuredLocation(title: "100 Demo Street")
                location.geoLocation = CLLocation(latitude: 37.3317, longitude: -122.0301)
                event.structuredLocation = location
                event.notes = "Simulator fixture for reviewing calendar details."
                event.addAlarm(EKAlarm(relativeOffset: -300))
                event.recurrenceRules = [EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)]
                try? store.save(event, span: .thisEvent)
            }
            return CalendarTimelineController(providers: [EventKitCalendarProvider(store: store)])
        }
        #endif
        let provider = DebugScheduleCalendarProvider(
            now: now, includesMarkerOverlap: markerOverlap,
            replayDay: args.contains("--demo-replay") ? yesterday(before: now) : nil,
            authorizationState: args.contains("--demo-calendar-denied") ? .denied : .fullAccess
        )
        return CalendarTimelineController(providers: [provider], isDemoMode: true)
    }

    private static func yesterday(before now: Date) -> Date {
        let calendar = Calendar.current, today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: -1, to: today) ?? today
    }

    /// One ended day with back-to-back sessions, overtime and a session that covers part of a meeting.
    private static func replaySessions(tasks: [TaskItem], on day: Date) -> [FocusSession] {
        // Task index and minutes of the day.
        let blocks: [(task: Int, minutes: ClosedRange<Double>)] = [
            (0, 510...535), (0, 540...565), (1, 640...665), (1, 670...695), (2, 700...735),
            (3, 870...895), (3, 910...935), (3, 940...980), (0, 1200...1225), (0, 1230...1255)
        ]
        return blocks.map { block in
            let end = day.addingTimeInterval(block.minutes.upperBound * 60)
            let minutes = block.minutes.upperBound - block.minutes.lowerBound
            return scheduleDemoSession(task: tasks[block.task], end: end, minutes: minutes)
        }
    }

    private static func scheduleSnapshot(now: Date, replaysYesterday: Bool) -> FocusStoreSnapshot {
        var snapshot = FocusSeedData.makeInitialSnapshot(now: now)
        let tasks = snapshot.tasks
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        snapshot.sessions = [
            scheduleDemoSession(task: tasks[0], end: now.addingTimeInterval(-25 * 60), minutes: 25),
            scheduleDemoSession(task: tasks[1], end: now.addingTimeInterval(-13 * 60), minutes: 12),
            scheduleDemoSession(task: tasks[0], end: yesterday.addingTimeInterval(3 * 60), minutes: 40)
        ]
        if replaysYesterday { snapshot.sessions = replaySessions(tasks: tasks, on: self.yesterday(before: now)) }
        return snapshot
    }

    /// A completed block from 23:50 to 0:15 that counts once, on the day it ends.
    private static func addMidnightSession(to snapshot: inout FocusStoreSnapshot, now: Date) {
        let readingID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")
        guard let task = snapshot.tasks.first(where: { $0.id == readingID }) else { return }
        let end = Calendar.current.startOfDay(for: now).addingTimeInterval(15 * 60)
        snapshot.sessions.append(scheduleDemoSession(task: task, end: end, minutes: 25))
    }

    private static func scheduleDemoSession(task: TaskItem, end: Date, minutes: Double) -> FocusSession {
        FocusSession(
            taskID: task.id, taskTitle: task.title, startedAt: end.addingTimeInterval(-minutes * 60), endedAt: end,
            plannedSeconds: 25 * 60, actualSeconds: minutes * 60, outcome: minutes < 25 ? .interrupted : .completed
        )
    }
}
#endif
