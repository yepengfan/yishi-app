import Foundation
import Testing
@testable import YishiCore

@MainActor
struct ResumeFirstTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private let morning = Date(timeIntervalSince1970: 1_767_603_600)

    @Test func sharedProjectionsFollowTheNewestSyncedTaskStopAndClearAfterCompletion() throws {
        let primary = TaskItem(title: "Primary", importanceScore: 0.9)
        let older = TaskItem(title: "Older", importanceScore: 0.4)
        let newest = TaskItem(title: "Newest", importanceScore: 0.2)
        let snapshot = FocusStoreSnapshot(tasks: [primary, older, newest], sessions: [
            stopped(newest, before: 60), stopped(older, before: 120), stopped(older, before: 30, queueID: UUID())
        ])
        let clock = ManualFocusClock(initialDate: morning)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore(initialSnapshot: snapshot))
        let projected = engine.planningTaskGroups(for: engine.rankedPlan(), at: morning, calendar: calendar)
        #expect(projected.undated.map(\.id) == [newest.id, primary.id, older.id])
        #expect(engine.menuBarTaskSelection(calendar: calendar).next?.task.id == newest.id)
        let widget = try widgetRoundTrip(engine)
        #expect(widget.taskGroups(at: morning, calendar: calendar).undated.map(\.id) == projected.undated.map(\.id))

        engine.completeTask(newest.id)
        let remaining = engine.planningTaskGroups(for: engine.rankedPlan(), at: morning, calendar: calendar)
        #expect(remaining.undated.map(\.id) == [primary.id, older.id])
        #expect(engine.menuBarTaskSelection(calendar: calendar).next == nil)
    }

    @Test func draggingAResumedDueTaskBackToItsAutomaticSlotStillEstablishesManualOrder() throws {
        let clock = ManualFocusClock(initialDate: morning)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let deadline = calendar.startOfDay(for: morning).addingTimeInterval(23 * 3_600)
        let first = try #require(engine.addTask(title: "First", importanceScore: 0.9, deadline: deadline))
        let resumed = try #require(engine.addTask(title: "Resumed", importanceScore: 0.5, deadline: deadline))
        engine.startMenuBarTimer(for: resumed.id)
        clock.advance(by: 60)
        engine.stopFocusSession()
        let stopped = engine.planningTaskGroups(for: engine.rankedPlan(), at: clock.now(), calendar: calendar)
        #expect(stopped.today.first?.id == resumed.id)
        #expect(engine.setTodayTaskOrder([first.id, resumed.id], calendar: calendar))
        let manual = engine.planningTaskGroups(for: engine.rankedPlan(), at: clock.now(), calendar: calendar)
        #expect(manual.hasManualTodayOrder)
        #expect(manual.today.map(\.id) == [first.id, resumed.id])
    }

    @Test func widgetPromotesAtTheScheduledStopWithoutWaitingForTheHost() throws {
        let clock = ManualFocusClock(initialDate: morning)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        engine.settings = FocusSettings(focusMinutes: 1, breakMinutes: 5)
        let first = try #require(engine.addTask(title: "First", importanceScore: 0.9))
        let timed = try #require(engine.addTask(title: "Timed", importanceScore: 0.2))
        engine.startMenuBarTimer(for: timed.id)
        let widget = try widgetRoundTrip(engine)
        #expect(widget.taskGroups(at: morning, calendar: calendar).undated.first?.id == first.id)
        let finished = morning.addingTimeInterval(60)
        #expect(widget.taskGroups(at: finished, calendar: calendar).undated.first?.id == timed.id)
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: finished))
        #expect(widget.recalculated(at: tomorrow, calendar: calendar).taskGroups(at: tomorrow, calendar: calendar)
            .undated.first?.id == first.id)
    }

    @Test func timedTaskStaysFirstWhenAnotherTaskEntersTheUrgencyGuardRail() throws {
        let clock = ManualFocusClock(initialDate: morning)
        let now = calendar.startOfDay(for: morning).addingTimeInterval(9 * 3_600)
        clock.set(now)
        let deadline = now.addingTimeInterval(14 * 3_600)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let due = try #require(engine.addTask(title: "Due tonight", deadline: deadline, userOverrideMinutes: 10))
        let resumed = try #require(engine.addTask(title: "Resume"))
        engine.startMenuBarTimer(for: resumed.id)
        clock.advance(by: 60)
        engine.stopFocusSession()
        let widget = engine.taskWidgetSnapshot()
        let midnight = try #require(calendar.dateInterval(of: .day, for: now)?.end)
        #expect(widget.refreshDates(after: clock.now(), calendar: calendar) == [deadline, midnight])
        clock.set(deadline.addingTimeInterval(-60))
        let plan = engine.rankedPlan()
        #expect(plan.first { $0.id == due.id }?.isUrgent == true)
        let expected = [resumed.id, due.id]
        #expect(engine.planningTaskGroups(for: plan, at: clock.now(), calendar: calendar).today.map(\.id) == expected)
        #expect(widget.recalculated(at: clock.now(), calendar: calendar)
            .taskGroups(at: clock.now(), calendar: calendar).today.map(\.id) == expected)
    }

    @Test func widgetMovesAnUrgentTaskFirstAtItsScheduledStopLikeTheApp() throws {
        let clock = ManualFocusClock(initialDate: calendar.startOfDay(for: morning).addingTimeInterval(7 * 3_600))
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        engine.settings = FocusSettings(focusMinutes: 25, breakMinutes: 5)
        let tasks = try urgentTasks(in: engine)
        engine.startMenuBarTimer(for: tasks[2].id)
        let widget = try widgetRoundTrip(engine)
        #expect(widget.taskGroups(at: clock.now(), calendar: calendar).today.map(\.id) == tasks.map(\.id))
        let expected = [tasks[2].id, tasks[0].id, tasks[1].id]
        let start = clock.now()
        // The end of the block, the end of the break, and well after "Break over".
        for minutes in [25.0, 30, 45] {
            clock.set(start.addingTimeInterval(minutes * 60))
            engine.tick()
            let now = clock.now()
            let app = engine.planningTaskGroups(for: engine.rankedPlan(at: now), at: now, calendar: calendar)
            #expect(app.today.map(\.id) == expected, "App at minute \(minutes)")
            let refreshed = widget.recalculated(at: now, calendar: calendar)
            #expect(refreshed.taskGroups(at: now, calendar: calendar).today.map(\.id) == expected, "Up Next at \(minutes)")
            #expect(refreshed.todayTasks(at: now, calendar: calendar).open.map(\.id) == expected, "Today at \(minutes)")
        }
    }

    @Test func completingTheSelectedTaskSelectsTheFirstTaskInTheList() throws {
        let clock = ManualFocusClock(initialDate: morning)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        _ = try #require(engine.addTask(title: "First", importanceScore: 0.9))
        let timed = try #require(engine.addTask(title: "Timed", importanceScore: 0.2))
        engine.startMenuBarTimer(for: timed.id)
        clock.advance(by: 60)
        engine.stopFocusSession()
        let quick = try #require(engine.addTask(title: "Quick", importanceScore: 0.2))
        #expect(engine.selectedTaskID == quick.id)
        engine.completeTask(quick.id)
        #expect(engine.selectedTaskID == timed.id)
    }

    @Test(arguments: [([2.0], false), ([59], false), ([60], true), ([30, 29], false), ([30, 30], true)])
    func aVisitPutsATaskFirstAfterOneMinuteOfFocus(blocks: [TimeInterval], isFirst: Bool) throws {
        let (engine, clock, tasks) = try undatedPair()
        for seconds in blocks { work(on: tasks[1], for: seconds, engine, clock) }
        try expectFirst(tasks[isFirst ? 1 : 0], engine, at: clock.now())
    }

    @Test func aShortBlockOfAnotherTaskChangesNothing() throws {
        let (engine, clock, tasks) = try undatedPair()
        let other = try #require(engine.addTask(title: "Other", importanceScore: 0.1))
        work(on: tasks[1], for: 25 * 60, engine, clock)
        work(on: other, for: 2, engine, clock)
        try expectFirst(tasks[1], engine, at: clock.now())
        work(on: other, for: 60, engine, clock)
        try expectFirst(other, engine, at: clock.now())
    }

    @Test func focusFromYesterdayDoesNotMakeAShortBlockCount() throws {
        let (engine, clock, tasks) = try undatedPair()
        work(on: tasks[1], for: 25 * 60, engine, clock)
        clock.advance(by: 24 * 3_600)
        try expectFirst(tasks[0], engine, at: clock.now())
        work(on: tasks[1], for: 2, engine, clock)
        try expectFirst(tasks[0], engine, at: clock.now())
    }

    private func undatedPair() throws -> (PomodoroEngine, ManualFocusClock, [TaskItem]) {
        let clock = ManualFocusClock(initialDate: morning)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let first = try #require(engine.addTask(title: "First", importanceScore: 0.9))
        return (engine, clock, [first, try #require(engine.addTask(title: "Timed", importanceScore: 0.2))])
    }

    private func work(on task: TaskItem, for seconds: TimeInterval, _ engine: PomodoroEngine, _ clock: ManualFocusClock) {
        engine.startMenuBarTimer(for: task.id)
        clock.advance(by: seconds)
        engine.stopFocusSession()
        clock.advance(by: 5)
    }

    private func expectFirst(
        _ task: TaskItem, _ engine: PomodoroEngine, at now: Date, _ location: SourceLocation = #_sourceLocation
    ) throws {
        let app = engine.planningTaskGroups(for: engine.rankedPlan(at: now), at: now, calendar: calendar)
        #expect(app.main.first?.title == task.title, "Tasks page", sourceLocation: location)
        let widget = try widgetRoundTrip(engine)
        #expect(widget.taskGroups(at: now, calendar: calendar).main.first?.title == task.title, "Widget", sourceLocation: location)
    }

    @Test func recalculatingAWidgetKeepsTheRunningTaskInItsOriginalSlot() throws {
        let now = calendar.startOfDay(for: morning).addingTimeInterval(9 * 3_600)
        let clock = ManualFocusClock(initialDate: now)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        engine.settings = FocusSettings(endBehavior: .keepCounting)
        let first = try #require(engine.addTask(
            title: "First", importanceScore: 0.95, deadline: now.addingTimeInterval(14 * 3_600), userOverrideMinutes: 10
        ))
        let running = try #require(engine.addTask(
            title: "Running", importanceScore: 0.8, deadline: now.addingTimeInterval(10 * 3_600), userOverrideMinutes: 10
        ))
        #expect(engine.rankedPlan(at: now).first?.id == first.id)
        engine.startMenuBarTimer(for: running.id)
        let widget = try widgetRoundTrip(engine)
        clock.advance(by: 7 * 3_600)
        let later = clock.now()
        let plan = engine.rankedPlan(at: later)
        #expect(plan.first?.id == running.id)
        let screen = engine.planningTaskGroups(for: plan, at: later, calendar: calendar)
        #expect(screen.today.map(\.id) == [first.id, running.id])
        let refreshed = widget.recalculated(at: later, calendar: calendar)
        #expect(refreshed.taskGroups(at: later, calendar: calendar).today.map(\.id) == screen.today.map(\.id))
    }

    /// Three Q1 tasks at risk today, in their automatic order.
    private func urgentTasks(in engine: PomodoroEngine) throws -> [TaskItem] {
        let due = engine.currentDate.addingTimeInterval(11 * 3_600)
        let tasks: [TaskItem] = try [("Report", 240), ("Slides", 200), ("Practice", 160)].map { title, minutes in
            try #require(engine.addTask(title: title, importanceScore: 0.8, deadline: due, userOverrideMinutes: minutes))
        }
        let plan = engine.rankedPlan()
        #expect(plan.map(\.id) == tasks.map(\.id))
        #expect(plan.allSatisfy { $0.quadrant == .q1 && $0.slackStatus == .guardRail })
        return tasks
    }

    private func stopped(_ task: TaskItem, before seconds: TimeInterval, queueID: UUID? = nil) -> FocusSession {
        FocusSession(
            taskID: task.id, taskTitle: task.title, startedAt: morning.addingTimeInterval(-seconds - 60),
            endedAt: morning.addingTimeInterval(-seconds), plannedSeconds: 1_500, actualSeconds: 60,
            outcome: .interrupted, queueID: queueID
        )
    }

    private func widgetRoundTrip(_ engine: PomodoroEngine) throws -> TaskWidgetSnapshot {
        let data = try JSONEncoder().encode(engine.taskWidgetSnapshot())
        return try JSONDecoder().decode(TaskWidgetSnapshot.self, from: data)
    }
}
