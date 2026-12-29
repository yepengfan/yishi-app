import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("Completed tasks")
struct CompletedTasksTests {
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_800_000_000))
    private let store = InMemoryFocusStore()
    private let engine: PomodoroEngine
    private let calendar: Calendar

    init() {
        engine = PomodoroEngine(clock: clock, store: store)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        self.calendar = calendar
    }

    /// A repeating task with everything a task can have, completed after a focus session.
    private func completeRepeatingTask() throws -> TaskItem {
        // Different deadlines, so the automatic order does not depend on the random task IDs.
        for (title, hours) in [("Before", 3.0), ("Report", 2), ("After", 1)] {
            _ = engine.addTask(
                title: title, deadline: clock.now().addingTimeInterval(hours * 3_600), reminder: .atTime, notes: "Notes",
                repeatRule: title == "Report" ? TaskRepeatRule(.daily) : nil, steps: [TaskStep(title: "Step", order: 0)]
            )
        }
        #expect(engine.setTodayTaskOrder(engine.tasks.map(\.id).reversed(), calendar: calendar))
        let id = try #require(engine.tasks.first { $0.title == "Report" }?.id)
        engine.launchFocus(on: id)
        clock.advance(by: 600)
        engine.completeFocusedTask()
        clock.advance(by: 60)
        return try #require(engine.tasks.first { $0.id == id })
    }

    @Test func undoOfARestoreIsExact() throws {
        let completed = try completeRepeatingTask()
        let (tasks, sessions, selected) = (engine.tasks, engine.sessions, engine.selectedTaskID)
        #expect(completed.recurrenceSeriesID != nil)

        #expect(engine.restoreTask(completed.id)?.recurrenceSeriesID == nil)
        #expect(engine.activeRestoreUndo()?.taskTitle == "Report")
        clock.advance(by: 3.4)
        engine.undoTaskRestore()

        #expect(engine.tasks == tasks)
        #expect(engine.sessions == sessions)
        #expect(engine.selectedTaskID == selected)
        #expect(try store.load()?.tasks == tasks)
        #expect(engine.activeRestoreUndo() == nil)
    }

    @Test func theLastCompletedTaskLeavesNothingSelectedAgain() throws {
        let id = try #require(engine.addTask(title: "Only")?.id)
        engine.completeTask(id)
        #expect(engine.selectedTaskID == nil)
        engine.restoreTask(id)
        #expect(engine.selectedTaskID == id)
        engine.undoTaskRestore()
        #expect(engine.selectedTaskID == nil)
    }

    @Test func onlyTheNewestActionCanBeUndone() throws {
        let completed = try completeRepeatingTask()
        let other = try #require(engine.tasks.first { $0.title == "After" })
        engine.deleteTask(other.id)
        engine.restoreTask(completed.id)
        #expect(engine.pendingDeletion == nil)
        #expect(try store.load()?.tasks.contains { $0.id == other.id } == false)

        engine.completeTask(completed.id)
        #expect(engine.activeRestoreUndo() == nil)
        #expect(engine.activeUndoCompletion() != nil)
        engine.restoreTask(completed.id)
        #expect(engine.activeUndoCompletion() == nil)
        engine.deleteTask(completed.id)
        #expect(engine.activeRestoreUndo() == nil)
        engine.undoDeletion()
        #expect(engine.tasks.contains { $0.id == completed.id && !$0.isCompleted })
    }

    @Test func anEditFromAnotherDeviceSurvivesTheUndo() throws {
        let completed = try completeRepeatingTask()
        engine.restoreTask(completed.id)
        var snapshot = try #require(try store.load())
        let index = try #require(snapshot.tasks.firstIndex { $0.id == completed.id })
        snapshot.tasks[index].title = "Renamed elsewhere"
        try store.save(snapshot)
        try engine.reloadStoredEntities()
        engine.undoTaskRestore()
        #expect(engine.tasks[index].title == "Renamed elsewhere")
        #expect(engine.tasks[index].completedAt == completed.completedAt)
    }

    @Test func aTaskThatVanishedElsewhereOffersNoUndo() throws {
        let completed = try completeRepeatingTask()
        engine.restoreTask(completed.id)
        try store.save(FocusStoreSnapshot())
        try engine.reloadStoredEntities()
        #expect(engine.activeRestoreUndo() == nil)
        engine.undoTaskRestore()
        #expect(engine.tasks.isEmpty)
    }

    @Test func aDayEndsAtMidnightOfTheCalendar() throws {
        let midnight = calendar.startOfDay(for: clock.now())
        engine.tasks = [-1.0, 0, 1].map { offset in
            TaskItem(title: "\(offset)", isCompleted: true, completedAt: midnight.addingTimeInterval(offset))
        }
        #expect(engine.completedTaskDays(calendar: calendar).map { $0.tasks.map(\.title) } == [["1.0", "0.0"], ["-1.0"]])
        var tokyo = calendar
        tokyo.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        #expect(engine.completedTaskDays(calendar: tokyo).count == 1)
    }

    @Test func anOldTaskWithoutACompletionTimeStandsUnderItsCreationDay() throws {
        engine.tasks = [TaskItem(title: "Old", isCompleted: true, createdAt: clock.now())]
        let day = try #require(engine.completedTaskDays(calendar: calendar).first)
        #expect(day.day == calendar.startOfDay(for: clock.now()))
        #expect(day.tasks.first?.completedAt == nil)
    }
}
