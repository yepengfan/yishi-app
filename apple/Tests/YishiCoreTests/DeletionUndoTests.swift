import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("Undo of a deletion")
struct DeletionUndoTests {
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_800_000_000))
    private let store = InMemoryFocusStore()
    private let engine: PomodoroEngine

    init() { engine = PomodoroEngine(clock: clock, store: store) }

    private func addTasks() throws -> [TaskItem] {
        // Different deadlines, so the automatic order does not depend on the random task IDs.
        for (title, minutes) in [("Three", 30.0), ("Two", 20), ("One", 10)] {
            let repeats = title == "Two"
            _ = engine.addTask(
                title: title, deadline: clock.now().addingTimeInterval(minutes * 60), reminder: .atTime, notes: "Notes of \(title)",
                repeatRule: repeats ? TaskRepeatRule(.daily) : nil, steps: [TaskStep(title: "Step", order: 0)]
            )
        }
        return engine.tasks
    }

    @Test func undoPutsTheTaskBackExactly() throws {
        let tasks = try addTasks()
        #expect(engine.setTodayTaskOrder([tasks[2].id, tasks[1].id, tasks[0].id]))
        engine.launchFocus(on: tasks[1].id)
        clock.advance(by: 120)
        engine.stopFocusSession()
        let before = engine.tasks
        let saved = try #require(try store.load())

        engine.deleteTask(tasks[1].id)
        #expect(engine.tasks.map(\.title) == ["One", "Three"])
        #expect(engine.pendingDeletion?.title == "Two")
        clock.advance(by: 3.4)
        engine.undoDeletion()
        #expect(engine.tasks == before)
        #expect(engine.selectedTaskID == tasks[1].id)
        #expect(engine.actualMinutes(for: tasks[1].id) == 2)
        #expect(engine.pendingDeletion == nil)
        #expect(try store.load()?.tasks == saved.tasks)
    }

    @Test func theStoreForgetsTheTaskOnlyWhenTheTimeIsOver() throws {
        let tasks = try addTasks()
        engine.deleteTask(tasks[0].id)
        #expect(try store.load()?.tasks == tasks)
        clock.advance(by: 3.5)
        engine.tick()
        #expect(engine.pendingDeletion == nil)
        #expect(try store.load()?.tasks == Array(tasks.dropFirst()))
        engine.undoDeletion()
        #expect(engine.tasks.count == 2)
    }

    @Test func closingTheAppInBetweenFinishesTheDeletion() throws {
        let tasks = try addTasks()
        engine.deleteTask(tasks[0].id)
        let relaunched = PomodoroEngine(clock: clock, store: store)
        #expect(relaunched.tasks == Array(tasks.dropFirst()))
        #expect(relaunched.pendingDeletion == nil)
        #expect(try store.load()?.tasks == Array(tasks.dropFirst()))
    }

    @Test func aSecondDeletionFinishesTheFirst() throws {
        let tasks = try addTasks()
        engine.deleteTask(tasks[0].id)
        engine.deleteTask(tasks[1].id)
        #expect(try store.load()?.tasks == Array(tasks.dropFirst()))
        engine.undoDeletion()
        #expect(engine.tasks == Array(tasks.dropFirst()))
    }

    @Test func onlyTheNewestActionCanBeUndone() throws {
        let tasks = try addTasks()
        engine.deleteTask(tasks[0].id)
        _ = engine.completeTask(tasks[2].id)
        #expect(engine.pendingDeletion == nil)
        #expect(engine.pendingUndoCompletion?.taskTitle == "Three")
        engine.deleteTask(tasks[1].id)
        #expect(engine.pendingUndoCompletion == nil)
    }

    @Test func aQueueItemGoesBackToItsPlace() throws {
        let queue = try #require(engine.addQueue(name: "Books", cadence: .daily(targetMinutes: 30), firstItemTitle: "A"))
        for title in ["B", "C"] { _ = engine.appendQueueItem(to: queue.id, title: title) }
        let before = engine.queues
        engine.deleteQueueItem(before[0].items[1].id, in: queue.id)
        #expect(engine.queues[0].items.map(\.title) == ["A", "C"])
        #expect(try store.load()?.queues == before)
        engine.undoDeletion()
        #expect(engine.queues == before)

        engine.deleteQueueItem(before[0].items[0].id, in: queue.id)
        engine.deleteQueue(queue.id)
        #expect(engine.pendingDeletion == nil)
        #expect(try store.load()?.queues.isEmpty == true)
    }

    @Test func aDeletedSelectedItemIsSelectedAgain() throws {
        let queue = try #require(engine.addQueue(name: "Books", cadence: .daily(targetMinutes: 30), firstItemTitle: "A"))
        engine.selectQueueHead(queueID: queue.id)
        engine.deleteQueueItem(queue.items[0].id, in: queue.id)
        #expect(engine.selectedQueueID == nil)
        engine.undoDeletion()
        #expect(engine.selectedQueueItemID == queue.items[0].id)
    }

    @Test func aTaskThatVanishedElsewhereCannotComeBack() throws {
        let tasks = try addTasks()
        engine.deleteTask(tasks[0].id)
        try store.save(FocusStoreSnapshot(tasks: Array(tasks.dropFirst())))
        try engine.reloadStoredEntities()
        #expect(engine.pendingDeletion == nil)
        engine.undoDeletion()
        #expect(engine.tasks.count == 2)
    }

    @Test func anEditFromAnotherDeviceSurvivesTheUndo() throws {
        let tasks = try addTasks()
        engine.deleteTask(tasks[0].id)
        var snapshot = try #require(try store.load())
        snapshot.tasks[0].title = "Renamed elsewhere"
        try store.save(snapshot)
        try engine.reloadStoredEntities()
        #expect(engine.tasks.count == 2)
        engine.undoDeletion()
        #expect(engine.tasks[0].title == "Renamed elsewhere")
    }
}
