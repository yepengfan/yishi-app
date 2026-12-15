import Foundation
import Testing
@testable import YishiCore

@Suite("Schedule day projection")
struct ScheduleDayTests {
    private let day = Date(timeIntervalSince1970: 1_762_041_600) // 2025-11-02 00:00 UTC
    private let task = UUID()

    private func calendar(_ zone: String = "UTC") throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    private func date(_ minutes: Double) -> Date { day.addingTimeInterval(minutes * 60) }

    private func session(_ start: Double, _ end: Double, actual: Double, outcome: SessionOutcome) -> FocusSession {
        FocusSession(
            taskID: task, taskTitle: "Draft", startedAt: date(start), endedAt: date(end),
            plannedSeconds: 25 * 60, actualSeconds: actual * 60, outcome: outcome
        )
    }

    private func event(_ id: String, _ start: Double, _ end: Double, free: Bool = false) -> CalendarEvent {
        CalendarEvent(
            id: id, title: id, startDate: date(start), endDate: date(end), isAllDay: false,
            availability: free ? .free : .busy, participationStatus: .accepted,
            calendarID: "calendar", calendarTitle: "Work", accountName: "Apple", sourceKind: .apple
        )
    }

    @Test func projectsBusyAndFreeEventsAtDayBoundaries() throws {
        let events = [event("overnight", -30, 30), event("overlap", 15, 45), event("free", 30, 90, free: true),
                      event("prior", -60, 0), event("tomorrow", 1440, 1500)]
        let projection = ScheduleDay(
            day: day, now: date(400), calendar: try calendar(), events: events,
            sessions: [], activeSession: nil
        )
        #expect(projection.events.map(\.event.id) == ["overnight", "overlap", "free"])
        #expect(projection.events.first?.interval.start == day)
        #expect(projection.scheduledSeconds == 3600)
        let hidden = ScheduleDay(
            day: day, now: date(400), calendar: try calendar(), events: events,
            hiddenCalendarIDs: ["calendar"], sessions: [], activeSession: nil
        )
        #expect(hidden.events.isEmpty)
    }

    @Test func projectsStoppedOverrunAndRunningEffort() throws {
        let stopped = session(30, 42, actual: 12, outcome: .interrupted)
        let completed = session(100, 140, actual: 40, outcome: .completed)
        let active = ActiveSessionContext(
            taskID: task, taskTitle: "Draft", startedAt: date(160), plannedSeconds: 1500, lastResumedAt: date(160)
        )
        let projection = ScheduleDay(
            day: day, now: date(190), calendar: try calendar(), events: [],
            sessions: [stopped, completed], activeSession: active
        )
        #expect(projection.spentSeconds == 82 * 60)
        #expect(projection.focus.map(\.status) == [.stoppedEarly, .overrun, .running])
        #expect(projection.focus.map(\.overrunStart) == [nil, date(125), date(185)])
        #expect(projection.tasks.first?.pips.map(\.kind) == [.partial(actualSeconds: 720), .completed, .active])
    }

    @Test func splitsRecordedEffortAcrossMidnightAndHidesFutureFocus() throws {
        let overnight = session(-20, 20, actual: 30, outcome: .completed)
        let future = session(1500, 1525, actual: 25, outcome: .completed)
        let today = ScheduleDay(
            day: day, now: date(90), calendar: try calendar(), events: [],
            sessions: [overnight, future], activeSession: nil
        )
        let yesterday = ScheduleDay(
            day: date(-60), now: date(90), calendar: try calendar(), events: [],
            sessions: [overnight], activeSession: nil
        )
        let tomorrow = ScheduleDay(
            day: date(1500), now: date(90), calendar: try calendar(), events: [event("future", 1500, 1525)],
            sessions: [future], activeSession: nil
        )
        #expect(today.spentSeconds == 900)
        #expect(yesterday.spentSeconds == 900)
        #expect(today.focus.first?.interval.start == day)
        #expect(yesterday.focus.first?.interval.end == day)
        #expect(tomorrow.focus.isEmpty)
        #expect(tomorrow.scheduledSeconds == 1500)
    }

    @Test @MainActor func pausedTimerFreezesAtItsLatestPause() throws {
        let clock = ManualFocusClock(initialDate: date(30))
        let engine = PomodoroEngine(
            clock: clock, store: InMemoryFocusStore(), settings: FocusSettings(endBehavior: .keepCounting)
        )
        let task = try #require(engine.addTask(title: "Draft"))
        engine.launchFocus(on: task.id)
        clock.advance(by: 300)
        engine.pauseFocus()
        clock.advance(by: 600)
        engine.resumeFocus()
        clock.advance(by: 120)
        engine.pauseFocus()
        clock.advance(by: 900)

        let projection = ScheduleDay(
            day: day, now: clock.now(), calendar: try calendar(), events: [],
            sessions: engine.sessions, activeSession: engine.activeSession
        )
        #expect(projection.focus.first?.status == .paused)
        #expect(projection.focus.first?.interval.end == date(47))
        #expect(projection.spentSeconds == 420)
    }

    @Test func attributesAnUninterruptedLiveSpanAcrossMidnight() throws {
        let active = ActiveSessionContext(
            taskID: task, taskTitle: "Draft", startedAt: date(-60), plannedSeconds: 1500,
            accumulatedActiveSeconds: 300, lastResumedAt: date(-10)
        )
        let today = ScheduleDay(
            day: day, now: date(10), calendar: try calendar(), events: [], sessions: [], activeSession: active
        )
        let yesterday = ScheduleDay(
            day: date(-60), now: date(10), calendar: try calendar(), events: [], sessions: [], activeSession: active
        )
        #expect(today.spentSeconds == 600)
        #expect(yesterday.spentSeconds == 900)
    }

    @Test func usesLocalDayAndPreservesRepeatedHour() throws {
        let losAngeles = try calendar("America/Los_Angeles")
        let localSunday = date(20 * 60)
        let projection = ScheduleDay(
            day: localSunday, now: localSunday, calendar: losAngeles, events: [event("prior", 60, 120)],
            sessions: [], activeSession: nil
        )
        let bounds = try #require(projection.interval)
        #expect(losAngeles.component(.hour, from: bounds.start) == 0)
        #expect(bounds.duration == 25 * 3600)
        #expect(projection.events.isEmpty)
    }
}
