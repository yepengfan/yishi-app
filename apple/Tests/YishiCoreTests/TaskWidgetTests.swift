import Foundation
import Testing
@testable import YishiCore

@MainActor
struct TaskWidgetTests {
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_765_171_200))
    private let store = InMemoryFocusStore()

    @Test func checklistTapsAreBoundToTheDisplayedStepAndPreserveRunningFocus() throws {
        let engine = PomodoroEngine(clock: clock, store: store)
        let first = TaskStep(title: "Outline", order: 0)
        let last = TaskStep(title: "Review", order: 1)
        let task = try #require(engine.addTask(title: "Report", steps: [first, last]))
        engine.startWidgetTask(task.id)

        engine.completeWidgetTask(task.id, displayedStepID: first.id)
        engine.completeWidgetTask(task.id, displayedStepID: first.id)
        engine.completeWidgetTask(task.id)
        #expect(engine.activeSession?.taskID == task.id)
        #expect(engine.pendingStepUndo == nil)
        let intermediate = try #require(engine.taskWidgetSnapshot().tasks.first?.checklist)
        #expect(intermediate.next?.id == last.id)
        #expect(intermediate.done == 1)
        #expect(intermediate.total == 2)

        engine.completeWidgetTask(task.id, displayedStepID: last.id)
        engine.completeWidgetTask(task.id, displayedStepID: last.id)
        #expect(engine.activeSession?.taskID == task.id)
        let bytes = try JSONEncoder().encode(engine.taskWidgetSnapshot())
        let stored = try JSONDecoder().decode(TaskWidgetSnapshot.self, from: bytes)
        let refreshed = stored.recalculated(at: clock.now(), calendar: .current)
        let checklist = try #require(refreshed.tasks.first?.checklist)
        #expect(checklist.next == nil)
        #expect(checklist.done == 2)

        clock.advance(by: 60)
        engine.completeWidgetTask(task.id)
        let reopened = PomodoroEngine(clock: clock, store: store)
        #expect(reopened.completedTasksSortedByRecency.first?.id == task.id)
        #expect(reopened.activeSession == nil)
        #expect(reopened.sessions.first?.actualSeconds == 60)
        #expect(engine.pendingUndoCompletion == nil)
    }

    @Test func interruptedEffortSurvivesSnapshotStorageAndTimelineRefresh() throws {
        let engine = PomodoroEngine(clock: clock, store: store)
        let task = try #require(engine.addTask(title: "Partial work", userOverrideMinutes: 50))
        engine.startWidgetTask(task.id)
        clock.advance(by: 10 * 60)
        engine.stopFocusSession()

        let saved = try JSONEncoder().encode(engine.taskWidgetSnapshot())
        let loaded = try JSONDecoder().decode(TaskWidgetSnapshot.self, from: saved)
        let refreshed = loaded.recalculated(at: clock.now(), calendar: .current)
        #expect(refreshed.tasks.first?.effort == [.partial(actualSeconds: 600), .remaining])
    }

    @Test func ignoresCompletedTargetsAndCompletesThroughRecurrence() throws {
        let engine = PomodoroEngine(clock: clock, store: store)
        let first = try #require(engine.addTask(
            title: "Repeat", deadline: clock.now().addingTimeInterval(-60), repeatRule: TaskRepeatRule(.daily)
        ))
        let second = try #require(engine.addTask(title: "Undated"))
        let previous = try #require(engine.addTask(title: "Previous"))
        engine.completeTask(previous.id)
        engine.startWidgetTask(previous.id)
        #expect(engine.activeSession == nil)
        engine.startWidgetTask(first.id)
        #expect(engine.activeSession?.taskID == first.id)
        engine.startWidgetTask(second.id)
        #expect(engine.activeSession?.taskID == first.id)
        engine.completeWidgetTask(first.id)
        engine.completeWidgetTask(first.id)
        let stored = try store.load()
        let saved = try #require(stored)
        #expect(saved.sessions.count == 1)
        #expect(saved.tasks.filter { $0.recurrencePredecessorID == first.id }.count == 1)
        #expect(engine.pendingUndoCompletion == nil)
    }

    @Test func refreshRecalculatesRankAndRadarWithoutAnAppWrite() throws {
        let engine = PomodoroEngine(clock: clock, store: store)
        let deadline = clock.now().addingTimeInterval(24 * 3_600)
        let task = try #require(engine.addTask(title: "Timed", deadline: deadline, userOverrideMinutes: 5))
        let before = engine.taskWidgetSnapshot()
        #expect(before.tasks.first?.quadrant == .q2)
        clock.set(deadline)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let refreshed = before.recalculated(at: deadline, calendar: calendar)
        let live = try #require(engine.rankedPlan().first)
        #expect(refreshed.tasks.map(\.id) == [task.id])
        #expect(refreshed.tasks.first?.quadrant == .q1)
        #expect(refreshed.tasks.first?.radarX == live.radarX)
        #expect(refreshed.tasks.first?.radarY == live.radarY)
    }

    @Test func mediumQuadrantsKeepsNextVisibleWhenALaterTaskRanksAheadInTheRadar() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let engine = PomodoroEngine(clock: clock, store: store)
        let today = try #require(engine.addTask(title: "Undated", importanceScore: 0.6))
        let later = try #require(engine.addTask(
            title: "Later", importanceScore: 0.95, deadline: clock.now().addingTimeInterval(72 * 3_600)
        ))
        #expect(engine.rankedPlan().first?.id == later.id)
        let snapshot = engine.taskWidgetSnapshot()
        #expect(snapshot.nextTasks(at: clock.now(), calendar: calendar).first?.id == today.id)
        let bucket = try #require(snapshot.quadrantBuckets(at: clock.now(), calendar: calendar, limit: 1)[.q2])
        #expect(bucket.visible.map(\.id) == [today.id])
        #expect(bucket.total == 2)
        #expect(bucket.overflow == 1)
    }

    @Test func widgetGroupsMirrorTasksAfterCompletingTodaysOccurrence() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = clock.now()
        let engine = PomodoroEngine(clock: clock, store: store)
        let today = TaskItem.encodedAllDayDeadline(for: now, calendar: calendar)
        let original = try #require(engine.addTask(
            title: "Reading", deadline: today, isDueAllDay: true, repeatRule: TaskRepeatRule(.daily), calendar: calendar
        ))
        engine.addTask(title: "Undated")
        engine.addTask(title: "Late", deadline: now.addingTimeInterval(-86_400))
        engine.addTask(title: "Upcoming", deadline: now.addingTimeInterval(72 * 3_600))
        engine.completeWidgetTask(original.id)

        let page = PlanningTaskGroups(
            tasks: engine.rankedPlan(at: now).map(\.task), now: now, calendar: calendar, timeZone: calendar.timeZone
        )
        let snapshot = engine.taskWidgetSnapshot()
        let widget = snapshot.taskGroups(at: now, calendar: calendar)
        #expect(widget.main.map(\.id) == page.main.map(\.id))
        #expect(widget.later.map(\.id) == page.later.map(\.id))
        #expect(widget.main.map(\.title) == ["Late", "Undated"])
        #expect(widget.later.map(\.title) == ["Reading", "Upcoming"])
        let nextReading = try #require(widget.later.first)
        #expect(nextReading.id != original.id)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        #expect(nextReading.displayDeadline(calendar: calendar) == tomorrow)
    }

    @Test func widgetRetainsManualTodayOrderAcrossSnapshotRefreshUntilLocalMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = clock.now()
        let engine = PomodoroEngine(clock: clock, store: store)
        let first = try #require(engine.addTask(title: "First", deadline: now.addingTimeInterval(7_200), userOverrideMinutes: 90))
        let second = try #require(engine.addTask(
            title: "Second", deadline: now.addingTimeInterval(10_800), userOverrideMinutes: 30
        ))
        let undated = try #require(engine.addTask(title: "Undated"))
        let future = try #require(engine.addTask(title: "Later", deadline: now.addingTimeInterval(86_400)))
        #expect(engine.setTodayTaskOrder([second.id, first.id], calendar: calendar))
        let added = try #require(engine.addTask(title: "New", deadline: now.addingTimeInterval(3_600), userOverrideMinutes: 120))
        let bytes = try JSONEncoder().encode(engine.taskWidgetSnapshot())
        let stored = try JSONDecoder().decode(TaskWidgetSnapshot.self, from: bytes)
        let refreshed = stored.recalculated(at: now, calendar: calendar).taskGroups(at: now, calendar: calendar)
        #expect(refreshed.today.map(\.id) == [second.id, first.id, added.id])
        #expect(refreshed.main.map(\.id) == [second.id, first.id, added.id, undated.id])
        #expect(refreshed.later.map(\.id) == [future.id])

        let midnight = try #require(calendar.dateInterval(of: .day, for: now)?.end)
        let nextDay = stored.recalculated(at: midnight, calendar: calendar).taskGroups(at: midnight, calendar: calendar)
        #expect(nextDay.today.map(\.id) == [added.id, first.id, second.id, future.id])
        #expect(nextDay.main.last?.id == undated.id)
    }

    @Test func publishesAfterRemoteApplyAndTimerTransitions() throws {
        let engine = PomodoroEngine(clock: clock, store: store)
        var published: [TaskWidgetSnapshot] = []
        engine.observeTaskWidgetChanges { published.append($0) }
        #expect(published.last?.tasks.isEmpty == true)

        let task = TaskItem(title: "Remote", createdAt: clock.now())
        var remote = FocusStoreSnapshot()
        remote.tasks = [task]
        try store.save(remote)
        try engine.reloadStoredEntities()
        #expect(published.last?.tasks.map(\.id) == [task.id])

        engine.startWidgetTask(task.id)
        #expect(published.last?.canStart(at: clock.now()) == false)
        engine.completeWidgetTask(task.id)
        #expect(published.last?.canStart(at: clock.now()) == true)
        #expect(published.last?.tasks.isEmpty == true)
    }

    @Test func groupsAndCountsDueDatesInTheWidgetCalendar() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Australia/Brisbane"))
        let engine = PomodoroEngine(clock: clock, store: store)
        let midnight = try #require(calendar.dateInterval(of: .day, for: clock.now())).end
        let done = try #require(engine.addTask(title: "Done"))
        engine.completeWidgetTask(done.id)
        engine.addTask(title: "Overdue", deadline: midnight.addingTimeInterval(-86_401))
        engine.addTask(title: "Timed", deadline: midnight.addingTimeInterval(-60))
        engine.addTask(
            title: "All day", deadline: TaskItem.encodedAllDayDeadline(for: clock.now(), calendar: calendar),
            isDueAllDay: true
        )
        engine.addTask(title: "Later", deadline: midnight)
        let snapshot = engine.taskWidgetSnapshot()
        #expect(snapshot.today(at: clock.now(), calendar: calendar).completed == 1)
        #expect(snapshot.today(at: clock.now(), calendar: calendar).total == 3)
        #expect(snapshot.today(at: midnight, calendar: calendar).completed == 0)
        #expect(snapshot.today(at: midnight, calendar: calendar).total == 1)
        #expect(snapshot.refreshDates(after: clock.now(), calendar: calendar)
            == [midnight.addingTimeInterval(-60), midnight])
    }
}
