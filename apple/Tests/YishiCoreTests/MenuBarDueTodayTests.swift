import Foundation
import Testing
@testable import YishiCore

@MainActor
struct MenuBarDueTodayTests {
    @Test
    func remainingRowsFollowTheManualTodayOrderWithTheLiveTaskOmitted() throws {
        let calendar = try Self.calendar("Australia/Brisbane")
        let now = try Self.date(12, 12, 12, in: calendar)
        let first = TaskItem(title: "Timed first", deadline: now)
        let second = TaskItem(title: "Timed second", deadline: now.addingTimeInterval(3_600))
        let third = try Self.allDay(12, 12, in: calendar)
        let engine = Self.engine([first, second, third], clock: ManualFocusClock(initialDate: now))
        let manual = [third.id, second.id, first.id]

        #expect(engine.setTodayTaskOrder(manual, calendar: calendar))
        #expect(engine.menuBarDueTasks(calendar: calendar).map(\.task.id) == manual)
        engine.startMenuBarTimer(for: second.id)
        #expect(engine.menuBarTaskSelection(calendar: calendar).remaining.map(\.task.id) == [third.id, first.id])
    }

    @Test
    func nextUsesPlanningRankAmongDueTasksIncludingOverdue() throws {
        let calendar = try Self.calendar("Australia/Brisbane")
        let now = try Self.date(12, 12, 12, in: calendar)
        let older = TaskItem(title: "Older", importanceScore: 0.1, deadline: try Self.date(12, 9, 18, in: calendar))
        let rankedFirst = TaskItem(
            title: "First by rank", importanceScore: 0.9, deadline: try Self.date(12, 11, 10, in: calendar)
        )
        let today = TaskItem(title: "Today", deadline: try Self.date(12, 12, 20, in: calendar))
        let later = TaskItem(title: "Later", importanceScore: 0.99, deadline: try Self.date(12, 13, 0, in: calendar))
        let engine = Self.engine([older, later, today, rankedFirst], clock: ManualFocusClock(initialDate: now))

        let selection = engine.menuBarTaskSelection(calendar: calendar)
        #expect(selection.next?.task.id == rankedFirst.id)
        #expect(selection.next?.isOverdue == true)
        #expect(selection.remaining.map(\.task.id) == [today.id, older.id])
        #expect(selection.todayCount == 3)
    }

    @Test
    func activeTaskStaysOutOfRemainingRowsAndAnUndatedTimerDoesNotHideDueTasks() throws {
        let calendar = try Self.calendar("Australia/Brisbane")
        let now = try Self.date(12, 12, 12, in: calendar)
        let due = TaskItem(title: "Due", deadline: now)
        let undated = TaskItem(title: "Undated")
        let engine = Self.engine([due, undated], clock: ManualFocusClock(initialDate: now))

        engine.startMenuBarTimer(for: due.id)
        #expect(engine.menuBarTaskSelection(calendar: calendar).next == nil)
        #expect(engine.menuBarTaskSelection(calendar: calendar).remaining.isEmpty)
        #expect(engine.menuBarTaskSelection(calendar: calendar).todayCount == 1)
        engine.startMenuBarTimer(for: undated.id, replacingActive: true)
        #expect(engine.menuBarTaskSelection(calendar: calendar).next == nil)
        #expect(engine.menuBarTaskSelection(calendar: calendar).remaining.map(\.task.id) == [due.id])
    }

    @Test
    func emptySelectionWithOnlyUndatedTasks() throws {
        let calendar = try Self.calendar("Australia/Brisbane")
        let now = try Self.date(12, 12, 12, in: calendar)
        let engine = Self.engine([TaskItem(title: "Undated")], clock: ManualFocusClock(initialDate: now))
        let selection = engine.menuBarTaskSelection(calendar: calendar)
        #expect(selection.next == nil)
        #expect(selection.remaining.isEmpty)
        #expect(selection.todayCount == 0)
    }

    @Test
    func followsAutomaticTasksOrderAndExcludesLaterCompletedAndUndatedTasks() throws {
        let calendar = try Self.calendar("Australia/Brisbane")
        let now = try Self.date(12, 12, 12, in: calendar)
        let oldest = TaskItem(title: "Oldest", deadline: try Self.date(12, 9, 18, in: calendar))
        let overdue = TaskItem(title: "Overdue", deadline: try Self.date(12, 11, 10, in: calendar))
        let morning = TaskItem(title: "Morning", deadline: try Self.date(12, 12, 9, in: calendar))
        let evening = TaskItem(title: "Evening", deadline: try Self.date(12, 12, 20, in: calendar))
        let allDay = try Self.allDay(12, 12, in: calendar)
        let completed = TaskItem(title: "Completed", deadline: oldest.deadline, completedAt: now)
        let tomorrow = TaskItem(title: "Tomorrow", deadline: try Self.date(12, 13, 0, in: calendar))
        let engine = Self.engine(
            [allDay, overdue, evening, completed, morning, tomorrow, oldest, TaskItem(title: "Undated")],
            clock: ManualFocusClock(initialDate: now)
        )

        let due = engine.menuBarDueTasks(calendar: calendar)
        let groups = PlanningTaskGroups(
            tasks: engine.planningListOrder(for: engine.rankedPlan(at: now)),
            now: now, calendar: calendar, timeZone: calendar.timeZone
        )
        #expect(due.map(\.task.id) == groups.today.map(\.id))
        #expect(Set(due.map(\.task.id)) == Set([oldest.id, overdue.id, morning.id, evening.id, allDay.id]))
        #expect(Set(due.filter(\.isOverdue).map(\.task.id)) == Set([oldest.id, overdue.id]))
    }

    @Test
    func refreshesAtMidnightAcrossTheSpringDSTTransition() throws {
        let calendar = try Self.calendar("America/Los_Angeles")
        let midnight = try Self.date(3, 9, 0, in: calendar)
        let clock = ManualFocusClock(initialDate: midnight.addingTimeInterval(-1))
        let sunday = try Self.allDay(3, 8, in: calendar)
        let monday = TaskItem(title: "Monday", deadline: midnight)
        let engine = Self.engine([monday, sunday], clock: clock)

        #expect(engine.menuBarDueTasks(calendar: calendar).map(\.task.id) == [sunday.id])
        clock.advance(by: 1)

        let due = engine.menuBarDueTasks(calendar: calendar)
        #expect(Set(due.map(\.task.id)) == Set([sunday.id, monday.id]))
        #expect(due.filter(\.isOverdue).map(\.task.id) == [sunday.id])
    }

    @Test
    func usesLocalDaysForTimedTasksAndPreservesTheCivilDateOfSyncedAllDayTasks() throws {
        let east = try Self.calendar("Australia/Brisbane")
        let west = try Self.calendar("America/Los_Angeles")
        let now = try Self.date(12, 12, 5, in: east)
        let allDay = try Self.allDay(12, 12, in: east)
        let timed = TaskItem(title: "Timed", deadline: now.addingTimeInterval(-6 * 3600))
        let engine = Self.engine([allDay, timed], clock: ManualFocusClock(initialDate: now))

        let dueEast = engine.menuBarDueTasks(calendar: east)
        #expect(Set(dueEast.map(\.task.id)) == Set([timed.id, allDay.id]))
        #expect(dueEast.filter(\.isOverdue).map(\.task.id) == [timed.id])
        let dueWest = engine.menuBarDueTasks(calendar: west)
        #expect(dueWest.map(\.task.id) == [timed.id])
        #expect(dueWest.map(\.isOverdue) == [false])
    }

    private static func engine(_ tasks: [TaskItem], clock: ManualFocusClock) -> PomodoroEngine {
        PomodoroEngine(clock: clock, store: InMemoryFocusStore(initialSnapshot: FocusStoreSnapshot(tasks: tasks)))
    }

    private static func calendar(_ timeZone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: timeZone))
        return calendar
    }

    private static func date(_ month: Int, _ day: Int, _ hour: Int, in calendar: Calendar) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)))
    }

    private static func allDay(_ month: Int, _ day: Int, in calendar: Calendar) throws -> TaskItem {
        let date = try date(month, day, 12, in: calendar)
        let deadline = TaskItem.encodedAllDayDeadline(for: date, calendar: calendar)
        return TaskItem(title: "All day", deadline: deadline, isDueAllDay: true)
    }
}
