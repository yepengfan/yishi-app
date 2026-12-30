import Foundation
import Testing
@testable import YishiCore

/// Stop on a paused timer ends the record at the pause.
@MainActor
@Suite("Stopping a paused timer")
struct PausedStopTests {
    /// Sunday 22:00 UTC, two hours before a new budget week.
    private let sundayNight = Date(timeIntervalSince1970: 1_798_408_800)
    private let clock: ManualFocusClock
    private let engine: PomodoroEngine

    init() {
        clock = ManualFocusClock(initialDate: sundayNight)
        engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func focusThenStopTheNextMorning(minutes: Double = 20) throws -> FocusSession {
        clock.advance(by: minutes * 60)
        engine.pauseFocus()
        clock.advance(by: 11 * 3600)
        return try #require(engine.finishSession(outcome: .interrupted))
    }

    private func day(_ date: Date) -> ScheduleDay {
        ScheduleDay(
            day: date, now: clock.now(), calendar: calendar, events: [], sessions: engine.sessions, activeSession: nil
        )
    }

    @Test func theRecordEndsAtThePauseAndKeepsItsMinutes() throws {
        #expect(calendar.component(.weekday, from: sundayNight) == 1)
        engine.launchFocus(on: try #require(engine.addTask(title: "Draft")).id)
        let session = try focusThenStopTheNextMorning()
        #expect(session.startedAt == sundayNight)
        #expect(session.endedAt == sundayNight.addingTimeInterval(1200))
        #expect(session.actualSeconds == 1200)
    }

    @Test func aStopWhileRunningStillEndsNow() throws {
        engine.launchFocus(on: try #require(engine.addTask(title: "Draft")).id)
        clock.advance(by: 600)
        engine.pauseFocus()
        clock.advance(by: 300)
        engine.resumeFocus()
        clock.advance(by: 300)
        let session = try #require(engine.finishSession(outcome: .interrupted))
        #expect(session.endedAt == clock.now())
        #expect(session.actualSeconds == 900)
    }

    @Test func scheduleAndReplayKeepTheBlockOnItsOwnDay() throws {
        engine.launchFocus(on: try #require(engine.addTask(title: "Draft")).id)
        _ = try focusThenStopTheNextMorning()
        let sunday = day(sundayNight), monday = day(clock.now())
        #expect(sunday.focus.map(\.interval) == [DateInterval(start: sundayNight, duration: 1200)])
        #expect(sunday.spentSeconds == 1200)
        #expect(monday.focus.isEmpty)
        let replay = try #require(DayReplay(day: sunday, sleep: SleepSchedule(), calendar: calendar))
        #expect(replay.totals.focusSeconds == 1200)
        #expect(DayReplay(day: monday, sleep: SleepSchedule(), calendar: calendar)?.totals.focusSeconds ?? 0 == 0)
    }

    @Test func theQueueBudgetCountsInTheWeekOfTheWork() throws {
        let queue = try #require(engine.addQueue(
            name: "Reading", cadence: .weekly(targetMinutes: 60), firstItemTitle: "Chapter 1"
        ))
        engine.launchFocus(onQueueID: queue.id)
        _ = try focusThenStopTheNextMorning()
        func spent(at date: Date) -> Int {
            BudgetedQueueEngine.evaluate(queue: queue, sessions: engine.sessions, now: date, calendar: calendar).cycleSpentMinutes
        }
        #expect(spent(at: sundayNight) == 20)
        #expect(spent(at: clock.now()) == 0)
    }

    @Test func completingAPausedTaskRecordsThePauseButCompletesNow() throws {
        let task = try #require(engine.addTask(title: "Draft"))
        engine.launchFocus(on: task.id)
        clock.advance(by: 600)
        engine.pauseFocus()
        clock.advance(by: 3600)
        engine.completeFocusedTask()
        let session = try #require(engine.sessions.last)
        #expect(session.endedAt == sundayNight.addingTimeInterval(600))
        #expect(engine.tasks.first?.completedAt == clock.now())
    }
}
