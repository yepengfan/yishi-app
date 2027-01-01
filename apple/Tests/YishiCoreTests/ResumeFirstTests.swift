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

    @Test func sharedProjectionsFollowTheNewestSyncedTaskStopAlsoAfterCompletion() throws {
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
        #expect(remaining.undated.map(\.id) == [older.id, primary.id])
        #expect(engine.menuBarTaskSelection(calendar: calendar).next?.task.id == older.id)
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
        for days in [1, 7] {
            let later = try #require(calendar.date(byAdding: .day, value: days, to: finished))
            #expect(widget.recalculated(at: later, calendar: calendar).taskGroups(at: later, calendar: calendar)
                .undated.first?.id == timed.id)
        }
    }

    @Test func aTimeZoneChangeKeepsTheLastTaskFirst() throws {
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: morning), store: InMemoryFocusStore())
        _ = try #require(engine.addTask(title: "First", importanceScore: 0.9))
        let timed = try #require(engine.addTask(title: "Timed", importanceScore: 0.2))
        engine.sessions = [stopped(timed, before: 60)]
        let widget = try widgetRoundTrip(engine)
        // The same moment is on the day before, and already on the next one.
        for hours in [-12, 14] {
            var calendar = calendar
            calendar.timeZone = try #require(TimeZone(secondsFromGMT: hours * 3_600))
            let app = engine.planningTaskGroups(for: engine.rankedPlan(), at: morning, calendar: calendar)
            #expect(app.main.first?.id == timed.id)
            #expect(widget.taskGroups(at: morning, calendar: calendar).main.first?.id == timed.id)
        }
    }

    /// Every view that draws asks for the order again, so a long history must cost only once after a change.
    @Test func aLongHistoryIsReadBackToTheLastWorkDayOnly() throws {
        let task = TaskItem(title: "Daily"), other = TaskItem(title: "Other")
        let sessions = (0..<20_000).map { stopped($0.isMultiple(of: 2) ? task : other, before: Double($0) * 4 * 3_600 + 60) }
        let engine = PomodoroEngine(
            clock: ManualFocusClock(initialDate: morning),
            store: InMemoryFocusStore(initialSnapshot: FocusStoreSnapshot(tasks: [task, other], sessions: sessions))
        )
        let stops = engine.recentTaskStops(at: morning, calendar: calendar)
        #expect(stops.map(\.taskID) == [task.id, other.id, task.id])
        let all = engine.planningHistory.taskStops(at: morning, excluding: nil, calendar: calendar)
        #expect(all.reduce(0) { count, _ in count + 1 } == sessions.count)
    }

    @Test func sessionsInAnyStoredOrderGiveTheLastTask() throws {
        let old = TaskItem(title: "Old"), last = TaskItem(title: "Last")
        let day: TimeInterval = 86_400
        let sessions = [stopped(last, before: 3 * day), stopped(old, before: 9 * day), stopped(old, before: 4 * day)]
        for order in [sessions, sessions.reversed()] {
            let engine = PomodoroEngine(
                clock: ManualFocusClock(initialDate: morning),
                store: InMemoryFocusStore(initialSnapshot: FocusStoreSnapshot(tasks: [old, last], sessions: order))
            )
            let groups = engine.planningTaskGroups(for: engine.rankedPlan(), at: morning, calendar: calendar)
            #expect(groups.main.first?.id == last.id)
        }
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
