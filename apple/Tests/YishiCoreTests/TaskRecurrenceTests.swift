import Foundation
import Testing
@testable import YishiCore

@MainActor
struct TaskRecurrenceTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }()

    @Test func missedOccurrencesRespectTheOriginalSchedule() throws {
        let now = try date("2026-12-16T07:00:00Z")
        let timed = try date("2026-12-13T23:00:00Z")
        let allDay = try date("2026-12-13T00:00:00Z")
        try expectNext(.daily, from: timed, after: now, "2026-12-16T23:00:00Z")
        try expectNext(.daily, from: allDay, after: now, "2026-12-17T00:00:00Z")
        try expectNext(.custom, interval: 3, from: allDay, after: now, "2026-12-19T00:00:00Z")
    }

    @Test func monthEndFallbackReturnsToTheAnchorDayAndCustomEachSkips() throws {
        let anchor = try date("2026-01-31T15:00:00Z")
        let schedule = TaskRecurrenceSchedule(rule: TaskRepeatRule(.monthly), anchor: anchor, calendar: calendar)
        let february = try date("2026-02-28T15:00:00Z")
        let march = try date("2026-03-31T15:00:00Z")
        let april = try date("2026-04-30T15:00:00Z")
        #expect(schedule.next(after: anchor) == february)
        #expect(schedule.next(after: february) == march)
        #expect(schedule.next(after: march) == april)
        try expectNext(.custom, frequency: .month, from: anchor, after: anchor, "2026-03-31T15:00:00Z")
        try expectNext(.custom, frequency: .month, monthPattern: .lastDay,
                       from: anchor, after: anchor, "2026-02-28T15:00:00Z")
    }

    @Test func presetsPreserveTheirCalendarCadence() throws {
        let friday = try date("2026-01-02T09:30:00Z")
        let thursday = try date("2026-01-01T09:30:00Z")
        try expectNext(.weekdays, from: friday, after: friday, "2026-01-05T09:30:00Z")
        try expectNext(.weekends, from: friday, after: friday, "2026-01-03T09:30:00Z")
        try expectNext(.weekly, from: friday, after: friday, "2026-01-09T09:30:00Z")
        try expectNext(.biweekly, from: friday, after: friday, "2026-01-16T09:30:00Z")
        try expectNext(.everyThreeMonths, from: thursday, after: thursday, "2026-04-01T09:30:00Z")
        try expectNext(.everySixMonths, from: thursday, after: thursday, "2026-07-01T09:30:00Z")
        try expectNext(.yearly, from: thursday, after: thursday, "2027-01-01T09:30:00Z")
    }

    @Test func customWeekdaysAndNthWeekday() throws {
        let monday = try date("2026-01-05T09:00:00Z")
        let friday = try date("2026-01-09T09:00:00Z")
        try expectNext(.custom, frequency: .week, interval: 2, weekdays: [.monday, .wednesday, .friday],
                       from: monday, after: friday, "2026-01-19T09:00:00Z")
        let secondMonday = try date("2026-01-12T09:00:00Z")
        try expectNext(.custom, frequency: .month, monthPattern: .nthWeekday(2, .monday),
                       from: secondMonday, after: secondMonday, "2026-02-09T09:00:00Z")
        let lastMonday = try date("2026-01-26T09:00:00Z")
        try expectNext(.custom, frequency: .month, monthPattern: .nthWeekday(-1, .monday),
                       from: lastMonday, after: lastMonday, "2026-02-23T09:00:00Z")
        let fifthThursday = try date("2026-01-29T09:00:00Z")
        try expectNext(.custom, frequency: .month, monthPattern: .nthWeekday(5, .thursday),
                       from: fifthThursday, after: fifthThursday, "2026-04-30T09:00:00Z")
    }

    @Test func earlyCompletionAndEndDate() throws {
        let anchor = try date("2026-12-28T15:00:00Z")
        let now = try date("2026-12-16T07:00:00Z")
        let end = try date("2027-01-28T00:00:00Z")
        let schedule = TaskRecurrenceSchedule(
            rule: TaskRepeatRule(.monthly, endDate: end), anchor: anchor, calendar: calendar
        )
        let next = try date("2027-01-28T15:00:00Z")
        #expect(schedule.next(after: max(anchor, now)) == next)
        #expect(schedule.next(after: next) == nil)
    }

    @Test func wallTimeFollowsDaylightSaving() throws {
        var pacific = calendar
        pacific.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let spring = try date("2026-03-07T17:00:00Z")
        let fall = try date("2026-10-31T16:00:00Z")
        let daily = TaskRepeatRule(.daily)
        let springNext = try date("2026-03-08T16:00:00Z")
        let fallNext = try date("2026-11-01T17:00:00Z")
        #expect(TaskRecurrenceSchedule(rule: daily, anchor: spring, calendar: pacific).next(after: spring) == springNext)
        #expect(TaskRecurrenceSchedule(rule: daily, anchor: fall, calendar: pacific).next(after: fall) == fallNext)
    }

    @Test func missingSpringTimeAndLeapDayMatchEventKit() throws {
        var pacific = calendar
        pacific.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let spring = try date("2027-03-13T10:37:00Z")
        let monthlySpring = try date("2027-02-14T10:37:00Z")
        let leap = try date("2028-02-29T17:00:00Z")
        let adjustedSpring = try date("2027-03-14T10:37:00Z")
        let adjustedLeap = try date("2029-02-28T17:00:00Z")
        let daily = TaskRecurrenceSchedule(rule: TaskRepeatRule(.daily), anchor: spring, calendar: pacific)
        let monthly = TaskRecurrenceSchedule(rule: TaskRepeatRule(.monthly), anchor: monthlySpring, calendar: pacific)
        let yearly = TaskRecurrenceSchedule(rule: TaskRepeatRule(.yearly), anchor: leap, calendar: pacific)
        #expect(daily.next(after: spring) == adjustedSpring)
        #expect(monthly.next(after: monthlySpring) == adjustedSpring)
        #expect(yearly.next(after: leap) == adjustedLeap)
    }

    @Test func remindersFollowCompleteUndoRestoreAndDelete() throws {
        let now = try date("2026-12-16T07:00:00Z")
        let due = try date("2026-12-16T09:00:00Z")
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        let task = try #require(engine.addTask(
            title: "Report", deadline: due, reminder: .atTime, repeatRule: TaskRepeatRule(.daily), calendar: calendar
        ))
        _ = engine.completeTask(task.id)
        let successor = try #require(engine.incompleteTasks.first)
        #expect(TaskReminderRequest.desired(for: engine.tasks, after: now, calendar: calendar).map(\.taskID) == [successor.id])
        _ = engine.undoTaskCompletion()
        #expect(TaskReminderRequest.desired(for: engine.tasks, after: now, calendar: calendar).map(\.taskID) == [task.id])
        _ = engine.completeTask(task.id)
        _ = engine.restoreTask(task.id)
        let desired = TaskReminderRequest.desired(for: engine.tasks, after: now, calendar: calendar)
        #expect(desired.map(\.taskID) == [task.id, successor.id])
        engine.deleteTask(successor.id)
        #expect(TaskReminderRequest.desired(for: engine.tasks, after: now, calendar: calendar).map(\.taskID) == [task.id])
    }

    @Test func completionKeepsFocusHistoryAndUndoReinstatesTheSameInstance() throws {
        let now = try date("2026-12-16T07:00:00Z")
        let clock = ManualFocusClock(initialDate: now)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let task = try #require(engine.addTask(
            title: "Report", importanceScore: 0.8, deadline: now, reminder: .atTime, userOverrideMinutes: 15,
            notes: "Agenda\nLinks", repeatRule: TaskRepeatRule(.daily), calendar: calendar
        ))
        engine.launchFocus(on: task.id)
        clock.advance(by: 120)
        _ = engine.completeTask(task.id)
        let next = try #require(engine.incompleteTasks.first)
        #expect(next.id != task.id)
        #expect(next.notes == task.notes)
        #expect(next.importanceScore == task.importanceScore)
        #expect(next.userOverrideMinutes == task.userOverrideMinutes)
        #expect(next.reminder == task.reminder)
        #expect(engine.completedTasks.first?.id == task.id)
        #expect(engine.completedTasks.first?.recurrence == nil)
        #expect(engine.actualMinutes(for: next.id) == 0)
        #expect(engine.previousOccurrenceMinutes(for: next) == [2])
        #expect(engine.pendingUndoCompletion?.nextDueDate == next.deadline)
        #expect(engine.undoTaskCompletion()?.id == task.id)
        #expect(engine.incompleteTasks.map(\.id) == [task.id])
        #expect(engine.incompleteTasks.first?.recurrence == task.recurrence)
        #expect(engine.actualMinutes(for: task.id) == 2)
        _ = engine.completeTask(task.id)
        #expect(engine.incompleteTasks.first?.id == next.id)
        let restored = engine.restoreTask(task.id)
        #expect(restored?.recurrence == nil)
        #expect(restored?.recurrenceSeriesID == nil)
        #expect(engine.incompleteTasks.contains { $0.id == next.id && $0.recurrence != nil })
    }

    @Test func previousOccurrencesAreTheLastThreeAndNothingWhenNoneHasTime() throws {
        let clock = ManualFocusClock(initialDate: try date("2026-12-16T07:00:00Z"))
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        var task = try #require(engine.addTask(title: "Report", repeatRule: TaskRepeatRule(.daily), calendar: calendar))
        func complete(afterSeconds seconds: TimeInterval) throws -> [Int] {
            if seconds > 0 {
                engine.launchFocus(on: task.id)
                clock.advance(by: seconds)
            }
            _ = engine.completeTask(task.id)
            task = try #require(engine.incompleteTasks.first)
            return engine.previousOccurrenceMinutes(for: task)
        }
        #expect(engine.previousOccurrenceMinutes(for: task) == [])
        #expect(try complete(afterSeconds: 0) == [])
        // The form would say 0 minutes for this one too.
        #expect(try complete(afterSeconds: 20) == [])
        #expect(try complete(afterSeconds: 600) == [0, 0, 10])
        #expect(try complete(afterSeconds: 0) == [0, 10, 0])
        #expect(try complete(afterSeconds: 0) == [10, 0, 0])
        #expect(try complete(afterSeconds: 0) == [])
    }

    @Test func repeatEnablesDueDateAndEditingItReanchors() throws {
        let now = try date("2026-12-16T07:00:00Z")
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        let rule = TaskRepeatRule(.monthly)
        let task = try #require(engine.addTask(title: "Report", repeatRule: rule, calendar: calendar))
        #expect(task.deadline == calendar.startOfDay(for: now))
        #expect(task.isDueAllDay)
        let updated = try date("2026-12-28T15:00:00Z")
        engine.updateTask(
            task.id, title: "Report", importanceScore: 0.7, deadline: updated, userOverrideMinutes: nil,
            repeatRule: rule, calendar: calendar
        )
        _ = engine.completeTask(task.id)
        let expected = try date("2027-01-28T15:00:00Z")
        #expect(engine.incompleteTasks.first?.deadline == expected)
    }

    @Test(arguments: [TaskRepeatPreset.weekly, .monthly, .custom])
    func editingTheSuccessorsRepeatReanchorsToItsOwnDueDate(_ preset: TaskRepeatPreset) throws {
        let monday = try date("2026-01-05T09:00:00Z")
        let tuesday = try date("2026-01-06T09:00:00Z")
        let clock = ManualFocusClock(initialDate: monday)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let task = try #require(engine.addTask(
            title: "Report", deadline: monday, repeatRule: TaskRepeatRule(.daily), calendar: calendar
        ))
        _ = engine.completeTask(task.id)
        let successor = try #require(engine.incompleteTasks.first)
        #expect(successor.deadline == tuesday)
        engine.updateTask(
            successor.id, title: successor.title, importanceScore: successor.importanceScore, deadline: tuesday,
            userOverrideMinutes: nil, repeatRule: TaskRepeatRule(preset, frequency: .month), calendar: calendar
        )
        _ = engine.completeTask(successor.id)
        let expected = try date(preset == .weekly ? "2026-01-13T09:00:00Z" : "2026-02-06T09:00:00Z")
        #expect(engine.incompleteTasks.first?.deadline == expected)
    }

    @Test func changingOnlyEndRepeatPreservesTheOriginalAnchor() throws {
        let january = try date("2026-01-31T09:00:00Z")
        let february = try date("2026-02-28T09:00:00Z")
        let march = try date("2026-03-31T09:00:00Z")
        let clock = ManualFocusClock(initialDate: january)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let task = try #require(engine.addTask(
            title: "Report", deadline: january, repeatRule: TaskRepeatRule(.monthly), calendar: calendar
        ))
        _ = engine.completeTask(task.id)
        let successor = try #require(engine.incompleteTasks.first)
        #expect(successor.deadline == february)
        let end = try date("2026-03-31T00:00:00Z")
        engine.updateTask(
            successor.id, title: successor.title, importanceScore: successor.importanceScore, deadline: february,
            userOverrideMinutes: nil, repeatRule: TaskRepeatRule(.monthly, endDate: end), calendar: calendar
        )
        _ = engine.completeTask(successor.id)
        #expect(engine.incompleteTasks.first?.deadline == march)
    }

    private func expectNext(
        _ preset: TaskRepeatPreset, frequency: TaskRepeatFrequency = .day, interval: Int = 1,
        weekdays: Set<Locale.Weekday> = [], monthPattern: TaskRepeatMonthPattern = .each,
        from anchor: Date, after cutoff: Date, _ expected: String
    ) throws {
        let rule = TaskRepeatRule(
            preset, frequency: frequency, interval: interval, weekdays: weekdays, monthPattern: monthPattern
        )
        let next = try date(expected)
        #expect(TaskRecurrenceSchedule(rule: rule, anchor: anchor, calendar: calendar).next(after: cutoff) == next)
    }

    private func date(_ iso8601: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: iso8601))
    }
}
