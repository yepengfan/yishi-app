import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("Move or delete a task from its row")
struct MoveTaskTests {
    private let clock: ManualFocusClock
    private let store = InMemoryFocusStore()
    private let engine: PomodoroEngine
    private let calendar: Calendar
    private let noon: Date

    init() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Australia/Brisbane"))
        self.calendar = calendar
        noon = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12)))
        clock = ManualFocusClock(initialDate: noon)
        engine = PomodoroEngine(clock: clock, store: store)
        engine.deviceCalendar = { [calendar] in calendar }
    }

    private func time(_ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)))
    }

    private func groups() -> PlanningTaskGroups {
        engine.planningTaskGroups(for: engine.rankedPlan(), at: clock.now(), calendar: calendar)
    }

    @Test func theReminderMovesWithTheDate() throws {
        let task = try #require(engine.addTask(title: "Call", deadline: time(16, 15), reminder: .oneHourBefore))
        engine.moveTask(task.id, to: .tomorrow, calendar: calendar)
        let moved = try #require(engine.tasks.first)
        #expect(moved.reminder == .oneHourBefore)
        #expect(moved.reminderFireDate(calendar: calendar) == (try time(17, 14)))
    }

    @Test func aReminderTimeThatHasPassedDoesNotFire() throws {
        let task = try #require(engine.addTask(title: "Call", deadline: time(18, 9), reminder: .atTime))
        engine.moveTask(task.id, to: .today, calendar: calendar)
        #expect(engine.tasks.first?.deadline == (try time(16, 9)))
        #expect(TaskReminderRequest.desired(for: engine.tasks, after: clock.now(), calendar: calendar).isEmpty)
    }

    @Test func anEditorThatWasOpenDuringTheMoveKeepsTheNewDate() throws {
        let rule = TaskRepeatRule(.daily)
        let task = try #require(engine.addTask(title: "Call", deadline: time(16, 15), repeatRule: rule, calendar: calendar))
        engine.moveTask(task.id, to: .tomorrow, calendar: calendar)
        var draft = TaskDraft(task, calendar: calendar)
        draft.title = "Call home"
        engine.updateTask(task.id, from: task, to: draft, calendar: calendar)
        let saved = try #require(engine.tasks.first)
        #expect(saved.title == "Call home")
        #expect(saved.deadline == (try time(17, 15)))
        #expect(saved.recurrence?.plannedDate == (try time(16, 15)))
    }

    @Test func aMoveTakesTheTaskOutOfTheManualOrder() throws {
        for hour in [15, 14, 13] { _ = engine.addTask(title: "\(hour)", deadline: try time(16, hour), calendar: calendar) }
        let ids = engine.tasks.map(\.id)
        #expect(engine.setTodayTaskOrder([ids[2], ids[0], ids[1]], calendar: calendar))
        let before = engine.tasks

        engine.moveTask(ids[2], to: .tomorrow, calendar: calendar)
        #expect(groups().today.map(\.id) == [ids[0], ids[1]])
        #expect(groups().hasManualTodayOrder)
        engine.undoTaskMove()
        #expect(engine.tasks == before)
        #expect(groups().today.map(\.id) == [ids[2], ids[0], ids[1]])

        engine.moveTask(ids[2], to: .tomorrow, calendar: calendar)
        engine.moveTask(ids[2], to: .today, calendar: calendar)
        #expect(groups().today.map(\.id) == [ids[0], ids[1], ids[2]])
    }

    @Test func aRunningOrPausedTaskStays() throws {
        let task = try #require(engine.addTask(title: "Call", deadline: time(16, 15)))
        engine.launchFocus(on: task.id)
        clock.advance(by: 120)
        engine.pauseFocus()
        engine.moveTask(task.id, to: .tomorrow, calendar: calendar)
        engine.deleteTaskOccurrence(task.id)
        #expect(engine.tasks == [task])
        #expect(engine.pendingMove == nil && engine.pendingDeletion == nil)

        engine.stopFocusSession()
        engine.moveTask(task.id, to: .tomorrow, calendar: calendar)
        #expect(groups().later.map(\.id) == [task.id])
    }

    @Test func onlyTheNewestActionCanBeUndone() throws {
        for title in ["Three", "Two", "One"] { _ = engine.addTask(title: title, deadline: try time(16, 15)) }
        let ids = engine.tasks.map(\.id)
        engine.moveTask(ids[0], to: .tomorrow, calendar: calendar)
        engine.deleteTask(ids[1])
        #expect(engine.activeMoveUndo() == nil)
        engine.moveTask(ids[2], to: .tomorrow, calendar: calendar)
        #expect(engine.pendingDeletion == nil)
        #expect(try store.load()?.tasks.map(\.id) == [ids[0], ids[2]])
        engine.completeTask(ids[0])
        #expect(engine.activeMoveUndo() == nil)
        engine.moveTask(ids[2], to: .today, calendar: calendar)
        #expect(engine.pendingUndoCompletion == nil)
    }

    @Test func aNewerEditIsNotUndoneByAMove() throws {
        let task = try #require(engine.addTask(title: "Call", deadline: time(16, 15)))
        engine.moveTask(task.id, to: .tomorrow, calendar: calendar)
        engine.updateTask(task.id, title: "Call", importanceScore: 1, deadline: try time(20, 8), userOverrideMinutes: nil)
        #expect(engine.activeMoveUndo() == nil)
        engine.undoTaskMove()
        #expect(engine.tasks.first?.deadline == (try time(20, 8)))
    }

    @Test func undoOfAMoveKeepsAnEditOfAnotherField() throws {
        let task = try #require(engine.addTask(title: "Call", deadline: time(16, 15)))
        engine.moveTask(task.id, to: .tomorrow, calendar: calendar)
        engine.updateImportance(for: task.id, importanceScore: 0.9)
        engine.undoTaskMove()
        #expect(engine.tasks.first?.importanceScore == 0.9)
        #expect(engine.tasks.first?.deadline == task.deadline)
    }

    // MARK: Repeating tasks

    private func repeating(_ preset: TaskRepeatPreset, due: Date, allDay: Bool = false, end: Date? = nil) throws -> TaskItem {
        try #require(engine.addTask(
            title: "Report", deadline: due, isDueAllDay: allDay, reminder: allDay ? .dayAtNine : .atTime, notes: "Agenda",
            repeatRule: TaskRepeatRule(preset, endDate: end), calendar: calendar,
            steps: [TaskStep(title: "Draft", isDone: true, order: 0)]
        ))
    }

    private func allDay(_ day: Int) throws -> Date { TaskItem.encodedAllDayDeadline(for: try time(day, 0), calendar: calendar) }

    @Test func aDailyTaskMovedToTomorrowTakesThePlaceOfTheNextOne() throws {
        let task = try repeating(.daily, due: allDay(16), allDay: true)
        engine.moveTask(task.id, to: .tomorrow, calendar: calendar)
        #expect(engine.tasks.first?.deadline == (try allDay(17)))
        engine.completeTask(task.id)
        #expect(engine.incompleteTasks.map(\.deadline) == [try allDay(18)])
    }

    /// The task page starts the rhythm again from a new date. A move from the row does not.
    @Test func aMoveBackAndForthKeepsTheRhythm() throws {
        let task = try repeating(.weekly, due: time(21, 10))
        engine.moveTask(task.id, to: .today, calendar: calendar)
        engine.moveTask(task.id, to: .tomorrow, calendar: calendar)
        #expect(engine.tasks.first?.recurrence?.plannedDate == task.deadline)
        #expect(engine.tasks.first?.recurrence?.anchor == task.recurrence?.anchor)
        engine.completeTask(task.id)
        let next = try #require(engine.incompleteTasks.first)
        #expect(next.deadline == (try time(28, 10)))
        #expect(next.recurrence?.plannedDate == nil)
    }

    @Test func savingTheTaskPageWithoutANewDateKeepsThePlannedDate() throws {
        let task = try repeating(.weekly, due: time(21, 10))
        engine.moveTask(task.id, to: .today, calendar: calendar)
        let moved = try #require(engine.tasks.first)
        engine.updateTask(
            task.id, title: "New title", importanceScore: 1, deadline: moved.deadline, userOverrideMinutes: nil,
            repeatRule: TaskRepeatRule(.weekly), calendar: calendar
        )
        engine.completeTask(task.id)
        #expect(engine.incompleteTasks.first?.deadline == (try time(28, 10)))
    }

    @Test func undoOfAMoveRestoresTheOccurrence() throws {
        let task = try repeating(.weekly, due: time(21, 10))
        engine.moveTask(task.id, to: .today, calendar: calendar)
        engine.undoTaskMove()
        #expect(engine.tasks == [task])
    }

    @Test func deletingAnOccurrenceContinuesTheSeries() throws {
        _ = engine.addTask(title: "Other", deadline: try time(16, 18))
        let task = try repeating(.daily, due: time(16, 15))
        _ = engine.addTask(title: "First", deadline: try time(16, 13))
        let before = engine.tasks

        engine.deleteTaskOccurrence(task.id)
        let next = try #require(engine.tasks.first { $0.title == "Report" })
        #expect(next.deadline == (try time(17, 15)))
        #expect(next.notes == "Agenda" && next.reminder == .atTime && next.steps.map(\.isDone) == [false])
        // Other devices hear of it only when it is final.
        #expect(try store.load()?.tasks == before)
        engine.undoDeletion()
        #expect(engine.tasks == before)
        #expect(try store.load()?.tasks == before)

        engine.deleteTaskOccurrence(task.id)
        clock.advance(by: 3.5)
        engine.tick()
        #expect(try store.load()?.tasks == engine.tasks)
        #expect(engine.tasks.map(\.title) == ["First", "Report", "Other"])
        #expect(!engine.tasks.contains { $0.id == task.id })
    }

    @Test func theLastOccurrenceLeavesNothing() throws {
        let task = try repeating(.daily, due: time(16, 15), end: allDay(16))
        engine.deleteTaskOccurrence(task.id)
        #expect(engine.tasks.isEmpty)
        engine.undoDeletion()
        #expect(engine.tasks == [task])
    }

    @Test func aDeletedOccurrenceIsReplacedAlsoWhenTheAppCloses() throws {
        let task = try repeating(.daily, due: time(16, 15))
        engine.deleteTaskOccurrence(task.id)
        let next = engine.tasks
        let relaunched = PomodoroEngine(clock: clock, store: store)
        #expect(relaunched.tasks == next)
        #expect(try store.load()?.tasks == next)
    }

    @Test func theUndoEndsWhenTheNextOccurrenceIsUsed() throws {
        let task = try repeating(.daily, due: time(16, 15))
        engine.deleteTaskOccurrence(task.id)
        let next = try #require(engine.tasks.first)
        engine.updateImportance(for: next.id, importanceScore: 0.1)
        #expect(engine.pendingDeletion == nil)
        #expect(try store.load()?.tasks == engine.tasks)

        engine.deleteTaskOccurrence(next.id)
        engine.launchFocus(on: try #require(engine.tasks.first).id)
        #expect(engine.pendingDeletion == nil)
        #expect(try store.load()?.tasks.count == 1)
    }

    @Test func aReloadDuringTheUndoTimeKeepsOneNextOccurrence() throws {
        let task = try repeating(.daily, due: time(16, 15))
        engine.deleteTaskOccurrence(task.id)
        let next = engine.tasks
        try engine.reloadStoredEntities()
        #expect(engine.tasks == next)
        engine.undoDeletion()
        #expect(engine.tasks == [task])
    }

    @Test func theTaskPageStillEndsTheSeries() throws {
        let task = try repeating(.daily, due: time(16, 15))
        engine.deleteTask(task.id)
        #expect(engine.tasks.isEmpty)
    }

    // MARK: The planned date in the file

    /// The repeat data of an app version from before the planned date.
    private struct OlderSchedule: Codable {
        let rule: TaskRepeatRule
        let anchor: Date
        let calendar: Calendar
        let allDay: Bool
    }

    @Test func olderDataHasNoPlannedDateAndOlderVersionsDropIt() throws {
        let task = try repeating(.weekly, due: time(21, 10))
        let plain = try #require(task.recurrence)
        engine.moveTask(task.id, to: .today, calendar: calendar)
        let moved = try #require(engine.tasks.first?.recurrence)

        let plainText = try #require(String(bytes: JSONEncoder().encode(plain), encoding: .utf8))
        #expect(!plainText.contains("plannedDate"))
        #expect(try JSONDecoder().decode(TaskRecurrenceSchedule.self, from: JSONEncoder().encode(moved)) == moved)
        let older = try JSONDecoder().decode(OlderSchedule.self, from: JSONEncoder().encode(moved))
        let returned = try JSONDecoder().decode(TaskRecurrenceSchedule.self, from: JSONEncoder().encode(older))
        #expect(returned == plain)
        // The one effect of an older version: the planned day comes once more.
        #expect(returned.next(afterDeadline: try time(16, 10), completedAt: noon, deviceCalendar: nil) == (try time(21, 10)))
        #expect(moved.next(afterDeadline: try time(16, 10), completedAt: noon, deviceCalendar: nil) == (try time(28, 10)))
    }
}
