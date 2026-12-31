import CloudKit
import Foundation
import Testing
import YishiCore
@testable import YishiSync

@MainActor
struct RecurringTaskSyncTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func twoOfflineCompletionsConvergeAndUndoCanBeRecompleted() throws {
        let clock = ManualFocusClock(initialDate: start)
        let phone = InMemoryFocusStore()
        let phoneEngine = PomodoroEngine(clock: clock, store: phone)
        let original = try #require(phoneEngine.addTask(
            title: "Report", deadline: start, notes: "Agenda", repeatRule: TaskRepeatRule(.daily)
        ))
        let initial = try #require(try phone.load())
        let mac = InMemoryFocusStore(initialSnapshot: initial)
        let macEngine = PomodoroEngine(clock: clock, store: mac)
        var phoneReplica = SyncReplica(legacy: initial)
        var macReplica = phoneReplica
        _ = phoneEngine.completeTask(original.id)
        let phoneComplete = try #require(try phone.load())
        phoneReplica.capture(old: initial, new: phoneComplete, now: start)
        _ = phoneEngine.undoTaskCompletion()
        let undone = try #require(try phone.load())
        phoneReplica.capture(old: phoneComplete, new: undone, now: start.addingTimeInterval(1))
        clock.advance(by: 2)
        _ = phoneEngine.completeTask(original.id)
        _ = macEngine.completeTask(original.id)
        phoneReplica.capture(old: undone, new: try #require(try phone.load()), now: clock.now())
        macReplica.capture(old: initial, new: try #require(try mac.load()), now: clock.now())
        let outgoing = phoneReplica.pending
        for entity in macReplica.pending { phoneReplica.receive(entity) }
        for entity in outgoing { macReplica.receive(entity) }
        let phoneTasks = phoneReplica.project(onto: initial).tasks
        let macTasks = macReplica.project(onto: initial).tasks
        #expect(phoneTasks == macTasks)
        #expect(phoneTasks.filter { !$0.isCompleted }.map(\.id) == phoneEngine.incompleteTasks.map(\.id))
        #expect(phoneTasks.filter { !$0.isCompleted }.first?.notes == "Agenda")
    }

    @Test func oldClientCompletionReconcilesOnBothDevices() throws {
        let clock = ManualFocusClock(initialDate: start)
        let first = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: first)
        var original = try #require(engine.addTask(
            title: "Report", deadline: start, notes: "Agenda", repeatRule: TaskRepeatRule(.daily)
        ))
        original.isCompleted = true
        original.completedAt = start
        let legacyCompletion = FocusStoreSnapshot(tasks: [original])
        let second = InMemoryFocusStore(initialSnapshot: legacyCompletion)
        try first.save(legacyCompletion)
        try engine.reloadStoredEntities()
        let other = PomodoroEngine(clock: clock, store: second)
        let successor = try #require(engine.incompleteTasks.first)
        #expect(other.incompleteTasks.map(\.id) == [successor.id])
        #expect(successor.notes == "Agenda")
        #expect(engine.completedTasks.first?.recurrence == nil)
        try engine.reloadStoredEntities()
        #expect(engine.incompleteTasks.map(\.id) == [successor.id])
    }

    @Test func receivingACloudSuccessorFirstKeepsOneOpenInstance() throws {
        let clock = ManualFocusClock(initialDate: start)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let original = try #require(engine.addTask(
            title: "Report", deadline: start, notes: "Agenda", repeatRule: TaskRepeatRule(.daily)
        ))
        let initial = try #require(try store.load())
        var receiver = SyncReplica(legacy: initial)
        var sender = receiver
        _ = engine.completeTask(original.id)
        let completed = try #require(try store.load())
        sender.capture(old: initial, new: completed, now: clock.now())
        let successor = try #require(engine.incompleteTasks.first)
        receiver.receive(try roundTrip(#require(sender.pending.first { $0.key.id == successor.id })))
        #expect(receiver.project(onto: initial).tasks.filter { !$0.isCompleted }.map(\.id) == [original.id])
        receiver.receive(try roundTrip(#require(sender.pending.first { $0.key.id == original.id })))
        #expect(receiver.project(onto: initial).tasks.filter { !$0.isCompleted } == [successor])

        _ = engine.undoTaskCompletion()
        sender.capture(old: completed, new: try #require(try store.load()), now: clock.now())
        let cancel = try #require(sender.pending.first { $0.key.id == successor.id })
        #expect(try roundTrip(cancel).isRecurrenceUndo == true)
    }

    /// The other device may already show the restored task. The undo is the newer change, so both end with the
    /// completed task in its series.
    @Test func undoOfARestoreReachesTheOtherDevice() throws {
        let clock = ManualFocusClock(initialDate: start)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let original = try #require(engine.addTask(title: "Report", deadline: start, repeatRule: TaskRepeatRule(.daily)))
        _ = engine.completeTask(original.id)
        let completed = try #require(try store.load())
        var sender = SyncReplica(legacy: completed)
        var receiver = sender

        _ = engine.restoreTask(original.id)
        let restored = try #require(try store.load())
        sender.capture(old: completed, new: restored, now: clock.now())
        receiver.receive(try roundTrip(#require(sender.pending.first { $0.key.id == original.id })))
        #expect(receiver.project(onto: completed).tasks.count { !$0.isCompleted } == 2)

        engine.undoTaskRestore()
        sender.capture(old: restored, new: try #require(try store.load()), now: clock.now())
        receiver.receive(try roundTrip(#require(sender.pending.first { $0.key.id == original.id })))
        let tasks = receiver.project(onto: completed).tasks
        #expect(Set(tasks.map(\.id)) == Set(completed.tasks.map(\.id)))
        #expect(tasks.first { $0.id == original.id } == completed.tasks.first { $0.id == original.id })
        #expect(sender.project(onto: completed).tasks == tasks)
    }

    /// One device moves or deletes an occurrence while the other completes it. Whatever is newer, one next one is open.
    @Test(arguments: ["today", "tomorrow", "delete"], [true, false])
    func oneOpenOccurrenceAfterBothDevicesChangedIt(action: String, completionIsNewer: Bool) throws {
        let week = 7.0 * 86_400
        let clock = ManualFocusClock(initialDate: start)
        let phone = InMemoryFocusStore()
        let phoneEngine = PomodoroEngine(clock: clock, store: phone)
        let due = action == "today" ? start.addingTimeInterval(3 * 86_400) : start.addingTimeInterval(3600)
        let original = try #require(phoneEngine.addTask(title: "Report", deadline: due, repeatRule: TaskRepeatRule(.weekly)))
        let initial = try #require(try phone.load())
        let mac = InMemoryFocusStore(initialSnapshot: initial)
        let macEngine = PomodoroEngine(clock: clock, store: mac)

        if action == "delete" {
            phoneEngine.deleteTaskOccurrence(original.id)
            phoneEngine.finishDeletion()
        } else {
            phoneEngine.moveTask(original.id, to: action == "today" ? .today : .tomorrow)
        }
        _ = macEngine.completeTask(original.id)
        var phoneReplica = SyncReplica(legacy: initial)
        var macReplica = phoneReplica
        let later = start.addingTimeInterval(1)
        phoneReplica.capture(old: initial, new: try #require(try phone.load()), now: completionIsNewer ? start : later)
        macReplica.capture(old: initial, new: try #require(try mac.load()), now: completionIsNewer ? later : start)
        let outgoing = phoneReplica.pending
        for entity in macReplica.pending { phoneReplica.receive(try roundTrip(entity)) }
        for entity in outgoing { macReplica.receive(try roundTrip(entity)) }

        let merged = phoneReplica.project(onto: initial)
        #expect(merged.tasks == macReplica.project(onto: initial).tasks)
        #expect(merged.tasks.count { !$0.isCompleted } == 1)

        // Whoever goes on from here gets one next occurrence, a week after the planned day.
        let store = InMemoryFocusStore(initialSnapshot: merged)
        let engine = PomodoroEngine(clock: clock, store: store)
        if engine.incompleteTasks.first?.id == original.id { _ = engine.completeTask(original.id) }
        #expect(engine.incompleteTasks.map(\.deadline) == [due.addingTimeInterval(week)])
        phoneReplica.capture(old: merged, new: try #require(try store.load()), now: later.addingTimeInterval(1))
        #expect(phoneReplica.project(onto: merged).tasks.count { !$0.isCompleted } == 1)
    }

    /// The other device completes an occurrence while its deletion here can still be undone.
    @Test func aCompletionDuringTheUndoTimeKeepsOneNextOccurrence() throws {
        let clock = ManualFocusClock(initialDate: start)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let original = try #require(engine.addTask(title: "Report", deadline: start, repeatRule: TaskRepeatRule(.daily)))
        let other = InMemoryFocusStore(initialSnapshot: try store.load())
        engine.deleteTaskOccurrence(original.id)
        _ = PomodoroEngine(clock: clock, store: other).completeTask(original.id)
        var arrived = try #require(try store.load())
        arrived.tasks = try #require(try other.load()).tasks
        try store.save(arrived)
        try engine.reloadStoredEntities()
        #expect(engine.incompleteTasks.count == 1)
        clock.advance(by: 4)
        engine.tick()
        #expect(engine.tasks.count == 1)
        #expect(engine.incompleteTasks.first?.deadline == start.addingTimeInterval(86_400))
        #expect(try store.load()?.tasks == engine.tasks)
    }

    @Test func theUndoOfADeletedOccurrenceSendsNothing() throws {
        let clock = ManualFocusClock(initialDate: start)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let original = try #require(engine.addTask(title: "Report", deadline: start, repeatRule: TaskRepeatRule(.daily)))
        let initial = try #require(try store.load())
        var replica = SyncReplica(legacy: initial)
        for entity in replica.pending { replica.acknowledge(entity) }
        engine.deleteTaskOccurrence(original.id)
        replica.capture(old: initial, new: try #require(try store.load()), now: clock.now())
        #expect(replica.pending.isEmpty)
        engine.undoDeletion()
        replica.capture(old: initial, new: try #require(try store.load()), now: clock.now())
        #expect(replica.pending.isEmpty)
    }

    private func roundTrip(_ entity: SyncEntity) throws -> SyncEntity {
        let record = try CloudRecordMapper.makeRecord(entity, zone: CKRecordZone.ID(zoneName: "Test"))
        return try CloudRecordMapper.entity(from: record)
    }
}
