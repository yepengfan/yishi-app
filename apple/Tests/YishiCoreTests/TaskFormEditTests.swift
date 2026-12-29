import Foundation
import Testing
@testable import YishiCore

/// Save in an editor writes only the fields the person changed since the editor opened.
@MainActor
@Suite("Editor saves")
struct TaskFormEditTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_007)
    private let engine: PomodoroEngine
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    init() {
        engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
    }

    private func openTask() throws -> TaskItem {
        try #require(engine.addTask(
            title: "Report", importanceScore: 0.72, deadline: now.addingTimeInterval(86_400), reminder: .atTime,
            userOverrideMinutes: 25, notes: "Draft", repeatRule: TaskRepeatRule(.weekly), calendar: calendar
        ))
    }

    private func save(_ opened: TaskItem, _ change: (inout TaskDraft) -> Void) {
        var draft = TaskDraft(opened, calendar: calendar)
        change(&draft)
        engine.updateTask(opened.id, from: opened, to: draft, calendar: calendar)
    }

    @Test func aRadarDragWhileTheFormIsOpenSurvivesARename() throws {
        let opened = try openTask()
        engine.updateImportance(for: opened.id, importanceScore: 0.1)
        save(opened) { $0.title = "Final report" }
        #expect(engine.tasks[0].title == "Final report")
        #expect(engine.tasks[0].importanceScore == 0.1)
    }

    @Test func everyUntouchedFieldKeepsTheChangeMadeElsewhere() throws {
        let opened = try openTask()
        var synced = opened
        synced.title = "Synced"
        synced.importanceScore = 0.24
        synced.deadline = now.addingTimeInterval(3 * 86_400)
        synced.reminder = .oneHourBefore
        synced.userOverrideMinutes = 60
        synced.notes = "Synced notes"
        synced.recurrence = TaskRecurrenceSchedule(
            rule: TaskRepeatRule(.daily), anchor: try #require(synced.deadline), calendar: calendar
        )
        synced.steps = [TaskStep(title: "Synced step", order: 0)]
        engine.tasks[0] = synced
        save(opened) { _ in }
        #expect(engine.tasks == [synced])
    }

    @Test func aFieldChangedOnBothSidesTakesTheFormValue() throws {
        let opened = try openTask()
        engine.updateImportance(for: opened.id, importanceScore: 0.1)
        save(opened) {
            $0.importanceScore = 0.85
            $0.notes = ""
        }
        #expect(engine.tasks[0].importanceScore == 0.85)
        #expect(engine.tasks[0].notes == nil)
    }

    @Test func aReminderThatNoLongerFitsTheDueDateIsNotWritten() throws {
        let opened = try openTask()
        engine.tasks[0].deadline = TaskItem.encodedAllDayDeadline(for: now, calendar: calendar)
        engine.tasks[0].isDueAllDay = true
        engine.tasks[0].reminder = .dayAtNine
        save(opened) { $0.reminder = .fiveMinutesBefore }
        #expect(engine.tasks[0].isDueAllDay)
        #expect(engine.tasks[0].reminder == .dayAtNine)
    }

    @Test func changingTheDueDateHereKeepsTheRepeatRuleFromElsewhere() throws {
        let opened = try openTask()
        let rule = TaskRepeatRule(.daily)
        engine.tasks[0].recurrence = TaskRecurrenceSchedule(
            rule: rule, anchor: try #require(opened.deadline), calendar: calendar
        )
        let moved = now.addingTimeInterval(5 * 86_400)
        save(opened) { $0.deadline = moved }
        #expect(engine.tasks[0].deadline == moved)
        #expect(engine.tasks[0].recurrence?.rule == rule)
        #expect(engine.tasks[0].recurrence?.anchor == moved)
    }

    @Test func stepsMergeAsBefore() throws {
        let task = try #require(engine.addTask(title: "Report", steps: [
            TaskStep(title: "Review", order: 0), TaskStep(title: "Draft", order: 1)
        ]))
        _ = engine.checkStep(task.steps[0].id, in: .task(task.id), offersUndo: false)
        save(task) { $0.steps[1].title = "Write" }
        #expect(engine.tasks[0].steps.map(\.title) == ["Review", "Write"])
        #expect(engine.tasks[0].steps.map(\.isDone) == [true, false])
    }

    @Test func theQueueItemEditorFollowsTheSameRule() throws {
        let queue = try #require(engine.addQueue(
            name: "Reading", cadence: .daily(targetMinutes: 30), firstItemTitle: "Chapter 1"
        ))
        let opened = queue.items[0]
        engine.updateQueueItem(opened.id, in: queue.id, title: "Chapter 1", notes: "From the Mac")
        engine.updateQueueItem(
            in: queue.id, from: opened, to: QueueItemDraft(title: "Chapter one", notes: "", steps: opened.steps)
        )
        #expect(engine.queues[0].items[0].title == "Chapter one")
        #expect(engine.queues[0].items[0].notes == "From the Mac")
    }
}
