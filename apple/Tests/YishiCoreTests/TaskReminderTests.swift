import Foundation
import Testing
@testable import YishiCore

struct TaskReminderTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
        return calendar
    }

    @Test func allDayReminderAndDeadlineRespectTheSpringClockChange() throws {
        let localDue = try date(2026, 3, 8, 0)
        let due = TaskItem.encodedAllDayDeadline(for: localDue, calendar: calendar)
        let task = TaskItem(title: "Report", deadline: due, isDueAllDay: true, reminder: .dayBeforeAtNine)
        let end = try date(2026, 3, 9, 0).addingTimeInterval(-1)
        let previousMorning = try date(2026, 3, 7, 9)
        let dueMorning = try date(2026, 3, 8, 9)
        #expect(task.effectiveDeadline(calendar: calendar) == end)
        #expect(task.reminderFireDate(calendar: calendar) == previousMorning)
        var brisbane = calendar
        brisbane.timeZone = TimeZone(identifier: "Australia/Brisbane") ?? .gmt
        let remoteDue = try #require(task.displayDeadline(calendar: brisbane))
        #expect(brisbane.component(.day, from: remoteDue) == 8)
        var edited = task
        edited.reminder = .dayAtNine
        #expect(edited.reminderFireDate(calendar: calendar) == dueMorning)
        edited.isCompleted = true
        #expect(edited.reminderFireDate(calendar: calendar) == nil)
    }

    @Test func timedOffsetsDistinguishElapsedMinutesAndCalendarDays() throws {
        let due = try date(2026, 3, 8, 3, 15)
        var task = TaskItem(title: "Report", deadline: due, reminder: .thirtyMinutesBefore)
        let beforeClockChange = try date(2026, 3, 8, 1, 45)
        let previousDay = try date(2026, 3, 7, 3, 15)
        #expect(task.reminderFireDate(calendar: calendar) == beforeClockChange)
        task.reminder = .oneDayBefore
        #expect(task.reminderFireDate(calendar: calendar) == previousDay)
        task.deadline = nil
        #expect(task.reminderFireDate(calendar: calendar) == nil)
    }

    @Test func reconciliationUpdatesOneIdentifierAndCancelsCompletedAndDeletedReminders() throws {
        let now = try date(2026, 3, 7, 8)
        var task = TaskItem(title: "Report", deadline: try date(2026, 3, 8, 9), reminder: .atTime)
        let original = try #require(TaskReminderRequest.desired(for: [task], after: now, calendar: calendar).first)
        task.reminder = .fiveMinutesBefore
        let edited = try #require(TaskReminderRequest.desired(for: [task], after: now, calendar: calendar).first)
        let update = TaskReminderChanges(desired: [edited], pending: [original])
        #expect(update.schedule == [edited])
        #expect(update.cancel.isEmpty)
        #expect(edited.id == original.id)
        #expect(TaskReminderChanges(desired: [edited], pending: [edited]).schedule.isEmpty)
        task.isCompleted = true
        let completed = TaskReminderRequest.desired(for: [task], after: now, calendar: calendar)
        #expect(TaskReminderChanges(desired: completed, pending: [edited]).cancel == [edited.id])
        task.isCompleted = false
        let restored = TaskReminderRequest.desired(for: [task], after: now, calendar: calendar)
        #expect(TaskReminderChanges(desired: restored, pending: []).schedule == [edited])
        #expect(TaskReminderChanges(desired: [], pending: [edited]).cancel == [edited.id])
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
    }
}
