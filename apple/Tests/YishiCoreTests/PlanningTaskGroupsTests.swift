import Foundation
import Testing
@testable import YishiCore

@MainActor
struct PlanningTaskGroupsTests {
    @Test func keepsUndatedOverdueAndTodayInTheirOriginalOrderAndSortsLater() throws {
        let now = try date("2026-12-16T23:59:59Z")
        let tomorrow = try date("2026-12-17T00:00:00Z")
        let overdue = TaskItem(title: "Overdue", deadline: now.addingTimeInterval(-86_400), createdAt: now)
        let today = TaskItem(title: "Today", deadline: tomorrow.addingTimeInterval(-86_400), isDueAllDay: true, createdAt: now)
        let undated = TaskItem(title: "Undated", createdAt: now)
        let allDay = TaskItem(title: "All day", deadline: tomorrow, isDueAllDay: true, createdAt: now)
        let timed = TaskItem(title: "Timed", deadline: tomorrow.addingTimeInterval(900), createdAt: now)
        let followingDay = TaskItem(title: "Following day", deadline: tomorrow.addingTimeInterval(86_400), createdAt: now)
        let completed = TaskItem(title: "Completed", deadline: tomorrow, isCompleted: true, createdAt: now)
        let tasks = [followingDay, undated, timed, overdue, today, allDay, completed]

        let before = group(tasks, now: now)
        #expect(before.main == [undated, overdue, today])
        #expect(before.later == [allDay, timed, followingDay])
        let after = group(tasks, now: tomorrow)
        #expect(after.main == [undated, timed, overdue, today, allDay])
        #expect(after.later == [followingDay])
    }

    @Test func timedDeadlinesFollowLocalTimeAndAllDayDeadlinesKeepTheirCivilDate() throws {
        let west = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let now = try date("2026-12-17T04:00:00Z")
        let deadline = try date("2026-12-17T00:00:00Z")
        let timed = TaskItem(title: "Timed", deadline: deadline, createdAt: now)
        let allDay = TaskItem(title: "All day", deadline: deadline, isDueAllDay: true, createdAt: now)
        #expect(group([timed, allDay], now: now).main == [timed, allDay])
        #expect(group([timed, allDay], now: now, timeZone: west).later == [allDay])
    }

    @Test(arguments: [
        ("2026-03-09T07:00:00Z", "2026-03-09T23:00:00Z"),
        ("2026-11-02T08:00:00Z", "2026-11-03T00:00:00Z")
    ])
    func opensAtMidnightAfterShortAndLongDays(midnight: String, due: String) throws {
        let west = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let start = try date(midnight)
        let before = start.addingTimeInterval(-1)
        let task = TaskItem(title: "Timed", deadline: try date(due), createdAt: before)
        #expect(group([task], now: before, timeZone: west).later == [task])
        #expect(group([task], now: start, timeZone: west).main == [task])
    }

    @Test func repeatingSuccessorGoesToLaterImmediatelyAndUndoRestoresTheOriginal() throws {
        let now = try date("2026-12-16T10:00:00Z")
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        let today = try date("2026-12-16T00:00:00Z")
        let tomorrow = try date("2026-12-17T00:00:00Z")
        let clock = ManualFocusClock(initialDate: now)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let task = try #require(engine.addTask(
            title: "Daily", deadline: today, isDueAllDay: true, repeatRule: TaskRepeatRule(.daily), calendar: calendar
        ))
        _ = engine.completeTask(task.id)
        let successor = try #require(engine.incompleteTasks.first)
        #expect(successor.recurrencePredecessorID == task.id)
        #expect(group(engine.tasks, now: clock.now()).later == [successor])
        #expect(engine.rankedPlan().map(\.id) == [successor.id])
        _ = engine.undoTaskCompletion()
        #expect(group(engine.tasks, now: clock.now()).main.map(\.id) == [task.id])
        #expect(group(engine.tasks, now: clock.now()).later.isEmpty)
        _ = engine.completeTask(task.id)
        clock.set(tomorrow)
        #expect(group(engine.tasks, now: clock.now()).main.count == 1)
        #expect(group(engine.tasks, now: clock.now()).later.isEmpty)
    }

    private func date(_ value: String) throws -> Date {
        try Date(value, strategy: .iso8601)
    }

    private func group(_ tasks: [TaskItem], now: Date, timeZone: TimeZone = .gmt) -> PlanningTaskGroups {
        PlanningTaskGroups(tasks: tasks, now: now, calendar: Calendar(identifier: .iso8601), timeZone: timeZone)
    }
}
