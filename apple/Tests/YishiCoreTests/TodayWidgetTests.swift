import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("Today widget")
struct TodayWidgetTests {
    // 2025-12-08 00:00 UTC
    private let day = Date(timeIntervalSince1970: 1_765_152_000)
    private let calendar = Self.calendar("UTC")
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_765_152_000))

    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    private func hour(_ hour: Double) -> Date { day.addingTimeInterval(hour * 3_600) }

    private func engine(_ endBehavior: FocusEndBehavior = .keepCounting) -> PomodoroEngine {
        PomodoroEngine(clock: clock, store: InMemoryFocusStore(), settings: FocusSettings(endBehavior: endBehavior))
    }

    private func stored(_ snapshot: TaskWidgetSnapshot) throws -> TaskWidgetSnapshot {
        try JSONDecoder().decode(TaskWidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
    }

    private func page(_ engine: PomodoroEngine, at now: Date) -> ScheduleDay {
        ScheduleDay(
            day: now, now: now, calendar: calendar, events: [], sessions: engine.sessions, activeSession: engine.activeSession
        )
    }

    private func expectSame(_ widget: ScheduleDay, _ page: ScheduleDay) {
        #expect(widget.spentSeconds == page.spentSeconds)
        #expect(widget.focus.map(\.id) == page.focus.map(\.id))
        #expect(widget.focus.map(\.interval) == page.focus.map(\.interval))
        #expect(widget.focus.map(\.status) == page.focus.map(\.status))
        #expect(widget.focus.map(\.overrunStart) == page.focus.map(\.overrunStart))
    }

    // MARK: Totals

    @Test func totalsMatchTheSchedulePageThroughEveryTimerState() throws {
        let engine = engine()
        let task = try #require(engine.addTask(title: "Draft"))
        clock.set(hour(8))
        engine.startWidgetTask(task.id)
        clock.advance(by: 12 * 60)
        engine.stopFocusSession()
        clock.set(hour(9))
        engine.startWidgetTask(task.id)
        clock.advance(by: 10 * 60)

        let running = try stored(engine.taskWidgetSnapshot())
        expectSame(running.scheduleDay(at: clock.now(), calendar: calendar), page(engine, at: clock.now()))
        #expect(running.scheduleDay(at: clock.now(), calendar: calendar).spentSeconds == 22 * 60)

        // A later timeline entry keeps counting without another app write.
        clock.advance(by: 20 * 60)
        engine.tick()
        let overtime = running.scheduleDay(at: clock.now(), calendar: calendar)
        expectSame(overtime, page(engine, at: clock.now()))
        #expect(overtime.focus.last?.overrunStart == hour(9).addingTimeInterval(1_500))

        engine.pauseFocus()
        clock.advance(by: 300)
        let paused = try stored(engine.taskWidgetSnapshot())
        expectSame(paused.scheduleDay(at: clock.now(), calendar: calendar), page(engine, at: clock.now()))
        #expect(paused.scheduleDay(at: clock.now(), calendar: calendar).focus.last?.status == .paused)

        engine.resumeFocus()
        engine.finishSession(outcome: .completed)
        let finished = try stored(engine.taskWidgetSnapshot())
        let widget = finished.scheduleDay(at: clock.now(), calendar: calendar)
        expectSame(widget, page(engine, at: clock.now()))
        #expect(widget.completedPomodoros == 1)
    }

    /// During the break, during Break over, and after the timer went away by itself.
    @Test(arguments: [27.0, 35, 41])
    func automaticBreakEndsTheBlockWithoutAnAppWrite(minutes: Double) throws {
        let engine = engine(.automaticBreak)
        let task = try #require(engine.addTask(title: "Draft"))
        clock.set(hour(9))
        engine.startWidgetTask(task.id)
        let early = try stored(engine.taskWidgetSnapshot())
        clock.advance(by: minutes * 60)
        let late = try stored(engine.taskWidgetSnapshot())

        let widgets = [early, late].map { $0.scheduleDay(at: clock.now(), calendar: calendar) }
        engine.tick()
        for widget in widgets {
            expectSame(widget, page(engine, at: clock.now()))
            #expect(widget.focus.map(\.status) == [.completed])
            #expect(widget.spentSeconds == 1_500)
            #expect(widget.completedPomodoros == 1)
        }
    }

    @Test func aBlockStoppedFromAPauseEndsWhereItWasPaused() throws {
        let engine = engine()
        let task = try #require(engine.addTask(title: "Draft"))
        clock.set(hour(9))
        engine.startWidgetTask(task.id)
        clock.advance(by: 10 * 60)
        engine.pauseFocus()
        clock.advance(by: 60 * 60)
        engine.stopFocusSession()

        let widget = try stored(engine.taskWidgetSnapshot()).scheduleDay(at: clock.now(), calendar: calendar)
        expectSame(widget, page(engine, at: clock.now()))
        #expect(widget.focus.map(\.interval.end) == [hour(9).addingTimeInterval(600)])
    }

    @Test func snapshotCarriesOnlyRecentSessionsAndReadsAnOlderFile() throws {
        let engine = engine()
        let task = try #require(engine.addTask(title: "Draft"))
        for start in [hour(9), hour(24 * 5 + 9)] {
            clock.set(start)
            engine.startWidgetTask(task.id)
            clock.advance(by: 1_500)
            engine.finishSession(outcome: .completed)
        }
        let snapshot = engine.taskWidgetSnapshot()
        #expect(snapshot.focusRecord?.sessions.count == 1)
        #expect(try stored(snapshot) == snapshot)

        let bytes = try JSONEncoder().encode(snapshot)
        var object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        object["focusRecord"] = nil
        let old = try JSONDecoder().decode(TaskWidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.tasks == snapshot.tasks)
        #expect(old.scheduleDay(at: clock.now(), calendar: calendar).focus.isEmpty)
    }

    /// Versions up to 2026-12 also stored the title and the dots of each finished task.
    @Test func countsFinishedTasksFromAFileOfAnEarlierVersion() throws {
        clock.set(hour(10))
        let engine = engine()
        let task = try #require(engine.addTask(title: "Draft", deadline: hour(12)))
        engine.completeWidgetTask(task.id)
        let snapshot = engine.taskWidgetSnapshot()
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot)) as? [String: Any])
        object["recentlyDone"] = [[
            "id": task.id.uuidString, "title": "Draft", "effort": [String](),
            "completedAt": hour(10).timeIntervalSinceReferenceDate
        ]]
        let old = try JSONDecoder().decode(TaskWidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old == snapshot)
        #expect(old.todayTasks(at: hour(11), calendar: calendar).doneCount == 1)
    }

    // MARK: Strip

    private func strip(
        _ sessions: [FocusSession] = [], active: ActiveSessionContext? = nil, now: Date, calendar: Calendar? = nil
    ) throws -> FocusDayStrip {
        let calendar = calendar ?? self.calendar
        let day = ScheduleDay(day: now, now: now, calendar: calendar, events: [], sessions: sessions, activeSession: active)
        return try #require(FocusDayStrip(day: day, now: now, calendar: calendar))
    }

    private func session(_ start: Double, minutes: Double, outcome: SessionOutcome = .completed) -> FocusSession {
        FocusSession(
            taskID: UUID(), taskTitle: "Draft", startedAt: hour(start), endedAt: hour(start).addingTimeInterval(minutes * 60),
            plannedSeconds: 1_500, actualSeconds: minutes * 60, outcome: outcome
        )
    }

    @Test func placesBlocksOnTheSixToMidnightRange() throws {
        let strip = try strip([session(6, minutes: 54), session(15, minutes: 25)], now: hour(15.5))
        #expect(strip.ticks.map(\.hour) == [6, 12, 18, 24])
        let positions: [Double] = [0, 6.0 / 18, 12.0 / 18, 1]
        #expect(strip.ticks.map(\.position) == positions)
        #expect(strip.now == 9.5 / 18)
        let overtime = try #require(strip.blocks.first)
        #expect(overtime.start == 0)
        #expect(abs(overtime.end - 0.05) < 0.000_001)
        #expect(abs(try #require(overtime.overrunStart) - 25.0 / 60 / 18) < 0.000_001)
        #expect(strip.blocks.last?.start == 0.5)
        #expect(strip.blocks.last?.overrunStart == nil)
    }

    @Test(arguments: [
        (5.5, [5, 12, 18, 24]), (4.99, [4, 12, 18, 24]), (3.2, [3, 6, 12, 18, 24]), (0.1, [0, 6, 12, 18, 24])
    ])
    func extendsBackToTheHourOfTheEarliestSession(start: Double, hours: [Int]) throws {
        let strip = try strip([session(start, minutes: 10), session(9, minutes: 25)], now: hour(10))
        #expect(strip.ticks.map(\.hour) == hours)
        #expect(strip.ticks.first?.position == 0)
        #expect(strip.blocks.allSatisfy { $0.start >= 0 && $0.end <= 1 && $0.start < $0.end })
    }

    @Test func hidesNowBeforeTheRangeStarts() throws {
        #expect(try strip(now: hour(5)).now == nil)
        #expect(try strip(now: hour(6)).now == 0)
    }

    @Test func clipsASessionThatCrossesMidnight() throws {
        let overnight = FocusSession(
            taskID: UUID(), taskTitle: "Late", startedAt: hour(-0.5), endedAt: hour(0.5), plannedSeconds: 1_500,
            actualSeconds: 3_600, outcome: .completed
        )
        let strip = try strip([overnight], now: hour(8))
        let block = try #require(strip.blocks.first)
        #expect(strip.ticks.first?.hour == 0)
        #expect(block.start == 0)
        #expect(block.overrunStart == 0)
        #expect(abs(block.end - 0.5 / 24) < 0.000_001)
    }

    @Test func outlinesRunningAndPausedTimers() throws {
        let running = ActiveSessionContext(
            taskID: UUID(), taskTitle: "Draft", startedAt: hour(9), plannedSeconds: 1_500, lastResumedAt: hour(9)
        )
        let live = try strip([session(8, minutes: 25)], active: running, now: hour(9.5))
        #expect(live.blocks.map(\.isRunning) == [false, true])
        #expect(live.blocks.last?.end == live.now)
        #expect(live.blocks.last?.overrunStart != nil)

        let paused = ActiveSessionContext(
            taskID: UUID(), taskTitle: "Draft", startedAt: hour(9), plannedSeconds: 1_500,
            accumulatedActiveSeconds: 600, lastPausedAt: hour(9).addingTimeInterval(600)
        )
        let frozen = try strip(active: paused, now: hour(10))
        #expect(frozen.blocks.map(\.isRunning) == [true])
        #expect(try #require(frozen.blocks.last?.end) < #require(frozen.now))
    }

    @Test func keepsCivilHoursOnADaylightSavingDay() throws {
        // 2025-11-02 is 25 hours long in Los Angeles, with a repeated 1 AM hour.
        let losAngeles = Self.calendar("America/Los_Angeles")
        let noon = try #require(losAngeles.date(from: DateComponents(year: 2025, month: 11, day: 2, hour: 12)))
        #expect(try strip(now: noon, calendar: losAngeles).now == 6.0 / 18)
        let early = FocusSession(
            taskID: UUID(), taskTitle: "Early", startedAt: noon.addingTimeInterval(-12.5 * 3_600),
            endedAt: noon.addingTimeInterval(-12.2 * 3_600), plannedSeconds: 1_500, actualSeconds: 1_080, outcome: .interrupted
        )
        let strip = try strip([early], now: noon, calendar: losAngeles)
        #expect(strip.ticks.map(\.hour) == [0, 6, 12, 18, 24])
        let positions: [Double] = [0, 7.0 / 25, 13.0 / 25, 19.0 / 25, 1]
        #expect(strip.ticks.map(\.position) == positions)
    }

    // MARK: Lock Screen

    /// The length of the 270-degree ring in points. The smallest Lock Screen circle leaves 56 points for it.
    private static let ringLength = 113.0

    @Test func keepsTwelveSessionsApartOnTheRing() throws {
        // Five-minute breaks, and an early start that stretches the range to the whole day.
        for first in [8.0, 0.5] {
            let day = (0..<12).map { session(first + Double($0) / 2, minutes: 25) }
            let segments = try strip(day, now: hour(20)).drawing(length: Self.ringLength).segments
            #expect(segments.count == 12)
            #expect(segments.allSatisfy { $0.length >= 1.4 })
            #expect(zip(segments, segments.dropFirst()).allSatisfy { $1.start - $0.end >= 0.8 })
        }
    }

    @Test func keepsTheShortestBlockVisibleAndInsideTheStrip() throws {
        let drawing = try strip([session(9, minutes: 1), session(23.99, minutes: 0.5)], now: hour(23.999))
            .drawing(length: Self.ringLength)
        #expect(drawing.segments.map(\.length) == [1, 1])
        #expect(try #require(drawing.segments.last).end == Self.ringLength)
        let now = try #require(drawing.now)
        #expect(now.start + FocusDayStrip.Drawing.nowLength <= Self.ringLength)
    }

    @Test func splitsOvertimeInTheDrawing() throws {
        let segments = try strip([session(8, minutes: 50), session(10, minutes: 25)], now: hour(12))
            .drawing(length: Self.ringLength).segments
        let overtime = try #require(segments.first)
        #expect(abs(overtime.regularLength - overtime.length / 2) < 0.000_001)
        #expect(segments.last?.regularLength == segments.last?.length)
    }

    @Test func theRunningOutlineStaysOpenAndEndsAtNow() throws {
        func drawing(pausedAt: Double?, now: Double) throws -> FocusDayStrip.Drawing {
            let active = ActiveSessionContext(
                taskID: UUID(), taskTitle: "Draft", startedAt: hour(9), plannedSeconds: 1_500,
                accumulatedActiveSeconds: pausedAt.map { ($0 - 9) * 3_600 } ?? 0,
                lastResumedAt: pausedAt == nil ? hour(9) : nil, lastPausedAt: pausedAt.map(hour)
            )
            return try strip(active: active, now: hour(now)).drawing(length: Self.ringLength)
        }
        let started = try drawing(pausedAt: nil, now: 9.02)
        let outline = try #require(started.segments.first)
        #expect(outline.isRunning)
        #expect(outline.length == 4.5)
        #expect(started.now?.start == outline.end)
        #expect(started.now?.endsRunningBlock == true)
        #expect(try drawing(pausedAt: nil, now: 9.9).now?.endsRunningBlock == true)

        // After a pause the day goes on without the block, so now gets its own mark.
        #expect(try drawing(pausedAt: 9.2, now: 11).now?.endsRunningBlock == false)
        let finished = try strip([session(9, minutes: 25)], now: hour(9.5)).drawing(length: Self.ringLength)
        #expect(finished.now?.endsRunningBlock == false)
        #expect(try strip(now: hour(5)).drawing(length: Self.ringLength).now == nil)
    }

    // MARK: Tasks

    @Test func listsTheOpenTodayGroupInPageOrderAndCountsTheFinishedTasks() throws {
        clock.set(hour(10))
        let engine = engine()
        let ids = ["A", "B", "C", "D"].compactMap { engine.addTask(title: $0, deadline: hour(20))?.id }
        let overdue = try #require(engine.addTask(title: "Overdue", deadline: hour(-20)))
        engine.addTask(title: "Undated")
        engine.addTask(title: "Tomorrow", deadline: hour(30))
        #expect(engine.setTodayTaskOrder([ids[3], ids[1], ids[0], ids[2], overdue.id], calendar: calendar))
        engine.completeWidgetTask(ids[1])
        clock.advance(by: 60)
        engine.completeWidgetTask(ids[3])

        let tasks = try stored(engine.taskWidgetSnapshot())
            .recalculated(at: clock.now(), calendar: calendar).todayTasks(at: clock.now(), calendar: calendar)
        let page = engine.planningTaskGroups(for: engine.rankedPlan(), at: clock.now(), calendar: calendar)
        #expect(tasks.open.map(\.id) == page.today.map(\.id))
        #expect(tasks.open.map(\.title) == ["A", "C", "Overdue"])
        #expect(tasks.doneCount == 2)
        #expect(tasks.total == 5)
    }

    @Test func midnightClearsFinishedTasksAndBringsInTheNextDay() throws {
        clock.set(hour(10))
        let engine = engine()
        let done = try #require(engine.addTask(title: "Done", deadline: hour(12)))
        engine.addTask(title: "Tomorrow", deadline: hour(30))
        engine.completeWidgetTask(done.id)
        let snapshot = try stored(engine.taskWidgetSnapshot())
        #expect(snapshot.todayTasks(at: hour(23.9), calendar: calendar).doneCount == 1)
        #expect(snapshot.todayTasks(at: hour(23.9), calendar: calendar).open.isEmpty)
        let next = snapshot.recalculated(at: hour(24), calendar: calendar).todayTasks(at: hour(24), calendar: calendar)
        #expect(next.doneCount == 0)
        #expect(next.open.map(\.title) == ["Tomorrow"])
    }

    // MARK: Timeline

    @Test func refreshesEveryQuarterHourUntilMidnight() throws {
        clock.set(hour(22.1))
        let engine = engine()
        engine.addTask(title: "Timed", deadline: hour(22.6))
        let dates = engine.taskWidgetSnapshot().todayRefreshDates(after: clock.now(), calendar: calendar)
        #expect(dates == [22.25, 22.5, 22.6, 22.75, 23, 23.25, 23.5, 23.75, 24].map(hour))
    }

    @Test func refreshesARunningBlockEveryFiveMinutesForAnHour() throws {
        clock.set(hour(9))
        let engine = engine()
        let task = try #require(engine.addTask(title: "Draft"))
        engine.selectDuration(minutes: 25)
        engine.startWidgetTask(task.id)
        let dates = engine.taskWidgetSnapshot().todayRefreshDates(after: clock.now(), calendar: calendar)
        #expect(Array(dates.prefix(12)) == (1...12).map { hour(9).addingTimeInterval(Double($0) * 300) })
        #expect(dates.dropFirst(12).first == hour(10.25))
        #expect(dates.last == hour(24))
        // The longest day still yields a bounded timeline.
        #expect(dates.count < 110)

        engine.pauseFocus()
        let paused = engine.taskWidgetSnapshot().todayRefreshDates(after: clock.now(), calendar: calendar)
        #expect(paused.first == hour(9.25))
    }

    @Test func publishesWhenASessionIsRecorded() throws {
        clock.set(hour(9))
        let engine = engine()
        let task = try #require(engine.addTask(title: "Draft"))
        var published: [TaskWidgetSnapshot] = []
        engine.observeTaskWidgetChanges { published.append($0) }
        engine.startWidgetTask(task.id)
        #expect(published.last?.focusRecord?.active?.taskID == task.id)
        clock.advance(by: 600)
        engine.stopFocusSession()
        #expect(published.last?.focusRecord?.active == nil)
        #expect(published.last?.focusRecord?.sessions.map(\.actualSeconds) == [600])
    }

    @Test func theCircleChecksOneStepAndPlayUsesTheMenuBarDefault() throws {
        clock.set(hour(9))
        let engine = engine()
        let step = TaskStep(title: "Outline", order: 0)
        let task = try #require(engine.addTask(title: "Draft", deadline: hour(12), steps: [step]))
        let row = try #require(engine.taskWidgetSnapshot().todayTasks(at: clock.now(), calendar: calendar).open.first)
        #expect(row.checklist?.next?.id == step.id)

        engine.startWidgetTask(row.id)
        #expect(engine.activeSession?.plannedSeconds == Double(engine.settings.focusMinutes * 60))
        engine.completeWidgetTask(row.id, displayedStepID: step.id)
        let checked = engine.taskWidgetSnapshot().todayTasks(at: clock.now(), calendar: calendar)
        #expect(checked.open.first?.checklist?.done == 1)
        #expect(checked.doneCount == 0)
        #expect(engine.activeSession?.taskID == task.id)

        clock.advance(by: 60)
        engine.completeWidgetTask(row.id)
        #expect(engine.taskWidgetSnapshot().todayTasks(at: clock.now(), calendar: calendar).doneCount == 1)
        #expect(engine.taskWidgetSnapshot().canStart(at: clock.now()))
    }
}
