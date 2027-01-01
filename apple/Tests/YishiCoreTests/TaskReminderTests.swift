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

    @Test func sameMinuteRemindersUsePriorityOrderAndDifferentMinutesStaySeparate() throws {
        let due = try date(2026, 3, 8, 9)
        let low = TaskItem(title: "Low", importanceScore: 0.1, deadline: due, reminder: .atTime)
        let high = TaskItem(
            title: "High", importanceScore: 0.9, deadline: due.addingTimeInterval(59), reminder: .atTime
        )
        let later = TaskItem(title: "Later", deadline: due.addingTimeInterval(60), reminder: .atTime)
        let now = due.addingTimeInterval(-60)
        let desired = TaskReminderRequest.desired(for: [low, later, high], after: now, calendar: calendar)
        #expect(desired.count == 2)
        #expect(desired.first?.members.map(\.title) == ["High", "Low"])
        #expect(desired.last?.taskID == later.id)
        #expect(desired.first?.fireDate == due.addingTimeInterval(59))

        let midMinute = due.addingTimeInterval(30)
        let alreadyDelivered = TaskReminderRequest.desired(for: [low, high], after: midMinute, calendar: calendar)
        #expect(alreadyDelivered.first?.taskID == high.id)
        let waiting = TaskReminderRequest.desired(for: [low, high], after: midMinute, calendar: calendar, pending: desired)
        #expect(waiting == Array(desired.prefix(1)))
        let remaining = TaskReminderRequest.desired(for: [low], after: midMinute, calendar: calendar, pending: waiting)
        #expect(remaining.first?.taskID == low.id)
        #expect(remaining.first?.fireDate == due.addingTimeInterval(59))
        #expect(remaining.first?.members.first?.fireDate == due)
        #expect(TaskReminderRequest.desired(for: [low], after: midMinute, calendar: calendar, pending: remaining) == remaining)
    }

    @Test func completingTasksReplacesTheGroupThenRestoresAndCancelsTheSingleton() throws {
        let due = try date(2026, 3, 8, 9)
        let now = due.addingTimeInterval(-60)
        var tasks = ["First", "Second", "Third"].map { TaskItem(title: $0, deadline: due, reminder: .atTime) }
        let three = TaskReminderRequest.desired(for: tasks, after: now, calendar: calendar)
        #expect(three.count == 1)
        tasks[0].isCompleted = true
        let two = TaskReminderRequest.desired(for: tasks, after: now, calendar: calendar)
        #expect(two.count == 1)
        let reduced = TaskReminderChanges(desired: two, pending: three)
        #expect(reduced.schedule == two)
        #expect(reduced.cancel.isEmpty)
        tasks[1].isCompleted = true
        let one = TaskReminderRequest.desired(for: tasks, after: now, calendar: calendar)
        #expect(one.first?.taskID == tasks[2].id)
        let singleton = TaskReminderChanges(desired: one, pending: two)
        #expect(singleton.schedule == one)
        #expect(singleton.cancel == two.map(\.id))
        tasks[2].isCompleted = true
        let none = TaskReminderRequest.desired(for: tasks, after: now, calendar: calendar)
        #expect(TaskReminderChanges(desired: none, pending: one).cancel == one.map(\.id))
    }

    @Test func relaunchKeepsNearestRequestsAndReservesSpaceForTimerAlerts() throws {
        let due = try date(2026, 3, 8, 9)
        let now = due.addingTimeInterval(-60)
        let tasks = (0..<70).map { minute in
            TaskItem(title: "Task \(minute)", deadline: due.addingTimeInterval(Double(minute * 60)), reminder: .atTime)
        }
        let desired = TaskReminderRequest.desired(for: tasks, after: now, calendar: calendar)
        let first = TaskReminderChanges(desired: desired, pending: [])
        #expect(first.schedule == Array(desired.prefix(63)))
        let relaunched = TaskReminderChanges(desired: desired, pending: Array(first.schedule.reversed()))
        #expect(relaunched.schedule.isEmpty)
        #expect(relaunched.cancel.isEmpty)
        let withTimer = TaskReminderChanges(
            desired: desired, pending: first.schedule, reservedSlots: 2
        )
        #expect(withTimer.schedule.isEmpty)
        #expect(withTimer.cancel == [desired[62].id])
    }

    @Test func changingTitlePriorityAndTimeReconcilesExistingRequests() throws {
        let due = try date(2026, 3, 8, 9)
        let now = due.addingTimeInterval(-60)
        var first = TaskItem(title: "First", importanceScore: 0.9, deadline: due, reminder: .atTime)
        var second = TaskItem(title: "Second", importanceScore: 0.2, deadline: due, reminder: .atTime)
        let original = TaskReminderRequest.desired(for: [first, second], after: now, calendar: calendar)
        #expect(original.first?.members.map(\.title) == ["First", "Second"])

        second.title = "Edited second"
        second.importanceScore = 1
        first.importanceScore = 0.2
        let edited = TaskReminderRequest.desired(for: [first, second], after: now, calendar: calendar)
        #expect(edited.first?.members.map(\.title) == ["Edited second", "First"])
        let replacement = TaskReminderChanges(desired: edited, pending: original)
        #expect(replacement.schedule == edited)
        #expect(replacement.cancel.isEmpty)

        first.deadline = due.addingTimeInterval(60)
        let separated = TaskReminderRequest.desired(for: [first, second], after: now, calendar: calendar)
        let split = TaskReminderChanges(desired: separated, pending: edited)
        #expect(split.schedule.map(\.taskID) == [second.id, first.id])
        #expect(split.cancel == edited.map(\.id))
    }

    @Test("A delivered reminder survives a new title, and nothing that ends or moves the reminder")
    func deliveredReminderFollowsItsTasks() throws {
        let due = try date(2026, 3, 8, 9)
        let task = TaskItem(title: "Report", deadline: due, reminder: .atTime)
        let other = TaskItem(title: "Slides", deadline: due, reminder: .atTime)
        let before = due.addingTimeInterval(-60)
        func current(_ tasks: [TaskItem], for delivered: [TaskItem]) throws -> Bool {
            let request = try #require(TaskReminderRequest.desired(for: delivered, after: before, calendar: calendar).first)
            return request.hasCurrentMember(in: Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) }), calendar: calendar)
        }
        func edited(_ change: (inout TaskItem) -> Void) -> TaskItem {
            var copy = task
            change(&copy)
            return copy
        }
        let renamed = edited { $0.title = "Final report" }
        #expect(try current([renamed], for: [task]))
        #expect(try current([renamed], for: [task, other]))
        #expect(try !current([], for: [task]))
        #expect(try !current([edited { $0.isCompleted = true }], for: [task]))
        #expect(try !current([edited { $0.deadline = due.addingTimeInterval(3600) }], for: [task]))
        #expect(try !current([edited { $0.reminder = .oneHourBefore }], for: [task]))
        #expect(try !current([edited { $0.reminder = nil }], for: [task]))
    }

    @Test @MainActor func recurringOccurrencesJoinTheirOwnMinuteAfterRelaunch() throws {
        let due = try date(2026, 3, 8, 9)
        let tomorrow = try date(2026, 3, 9, 9)
        let clock = ManualFocusClock(initialDate: due.addingTimeInterval(-60))
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let repeating = try #require(engine.addTask(
            title: "Repeating", importanceScore: 0.9, deadline: due,
            reminder: .atTime, repeatRule: TaskRepeatRule(.daily), calendar: calendar
        ))
        let today = try #require(engine.addTask(title: "Today", deadline: due, reminder: .atTime))
        let next = try #require(engine.addTask(title: "Tomorrow", deadline: tomorrow, reminder: .atTime))
        let pending = TaskReminderRequest.desired(for: engine.tasks, after: clock.now(), calendar: calendar)
        #expect(pending.first?.members.map(\.taskID).contains(repeating.id) == true)
        #expect(pending.last?.taskID == next.id)

        _ = engine.completeTask(repeating.id)
        let reopened = PomodoroEngine(clock: clock, store: store)
        let updated = TaskReminderRequest.desired(for: reopened.tasks, after: clock.now(), calendar: calendar)
        #expect(updated.first?.taskID == today.id)
        #expect(updated.last?.fireDate == tomorrow)
        #expect(Set(updated.last?.members.map(\.title) ?? []) == ["Repeating", "Tomorrow"])
        let changes = TaskReminderChanges(desired: updated, pending: pending)
        #expect(changes.schedule == updated)
        #expect(changes.cancel == pending.map(\.id))
        #expect(TaskReminderChanges(desired: updated, pending: updated).schedule.isEmpty)
    }

    @Test("A postponed reminder follows its task, also when the app reads the pending requests after a restart")
    func postponedReminderFollowsItsTask() throws {
        let due = try date(2026, 3, 8, 9)
        let task = TaskItem(title: "Report", deadline: due, reminder: .oneHourBefore)
        let start = due.addingTimeInterval(-7200)
        let early = try #require(TaskReminderRequest.desired(for: [task], after: start, calendar: calendar).first)
        let press = due.addingTimeInterval(-3590.4)
        let postponed = try #require(early.postponed(at: press, tasks: [task], calendar: calendar))
        #expect(postponed.id == early.id)
        #expect(postponed.fireDate == due.addingTimeInterval(-2991))
        #expect(postponed.members.first?.fireDate == early.fireDate)

        let stored = try PropertyListEncoder().encode(postponed.members)
        let members = try PropertyListDecoder().decode([TaskReminderRequest.Member].self, from: stored)
        let pending = try [#require(TaskReminderRequest(members: members, deliveryDate: postponed.fireDate))]
        func desired(_ change: (inout TaskItem) -> Void) -> [TaskReminderRequest] {
            var copy = task
            change(&copy)
            return TaskReminderRequest.desired(for: [copy], after: press, calendar: calendar, pending: pending)
        }
        #expect(desired { _ in } == pending)
        #expect(desired { $0.title = "Final report" }.first?.fireDate == postponed.fireDate)
        #expect(desired { $0.isCompleted = true }.isEmpty)
        #expect(desired { $0.reminder = nil }.isEmpty)
        #expect(desired { $0.deadline = due.addingTimeInterval(-1800) }.isEmpty)
        // The new reminder is at the old time, but the date is another one.
        #expect(desired { ($0.deadline, $0.reminder) = (due.addingTimeInterval(-3600), .atTime) }.isEmpty)
        let moved = desired { $0.deadline = due.addingTimeInterval(86_400) }
        #expect(moved.map(\.fireDate) == [due.addingTimeInterval(82_800)])
        #expect(TaskReminderRequest.desired(for: [task], after: postponed.fireDate, calendar: calendar, pending: pending).isEmpty)

        let again = try #require(pending[0].postponed(at: postponed.fireDate, tasks: [task], calendar: calendar))
        #expect(again.fireDate == postponed.fireDate.addingTimeInterval(600))
    }

    @Test func onlyACurrentReminderOfOneTaskCanBePostponed() throws {
        let due = try date(2026, 3, 8, 9)
        let task = TaskItem(title: "Report", deadline: due, reminder: .atTime)
        let other = TaskItem(title: "Slides", deadline: due, reminder: .atTime)
        let before = due.addingTimeInterval(-60)
        let request = try #require(TaskReminderRequest.desired(for: [task], after: before, calendar: calendar).first)
        let merged = try #require(TaskReminderRequest.desired(for: [task, other], after: before, calendar: calendar).first)
        #expect(merged.postponed(at: due, tasks: [task, other], calendar: calendar) == nil)
        #expect(request.postponed(at: due, tasks: [], calendar: calendar) == nil)
        var completed = task
        completed.isCompleted = true
        #expect(request.postponed(at: due, tasks: [completed], calendar: calendar) == nil)
        // The data file can be closed. The next reconciliation checks the task.
        #expect(request.postponed(at: due, tasks: nil, calendar: calendar)?.fireDate == due.addingTimeInterval(600))

        // A reminder that an older version of the app delivered does not know the date of its task.
        let old = TaskReminderRequest(taskID: task.id, title: task.title, fireDate: due)
        let postponed = try #require(old.postponed(at: due, tasks: [task], calendar: calendar))
        #expect(TaskReminderRequest.desired(for: [task], after: due, calendar: calendar, pending: [postponed]) == [postponed])
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
    }
}
