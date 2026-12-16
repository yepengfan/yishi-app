import CloudKit
import Foundation
import Testing
import YishiCore
@testable import YishiSync

struct TaskStepSyncTests {
    @Test func concurrentStepEditsRoundTripAsIndependentCloudRecords() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let task = TaskItem(title: "Report", createdAt: start, steps: [
            TaskStep(title: "Draft", order: 0), TaskStep(title: "Review", order: 1)
        ])
        let baseline = FocusStoreSnapshot(tasks: [task])
        var phone = SyncReplica(legacy: baseline)
        var mac = SyncReplica(legacy: baseline)
        for entity in phone.pending { phone.receive(entity) }
        for entity in mac.pending { mac.receive(entity) }
        var checked = baseline
        checked.tasks[0].steps[0].isDone = true
        var edited = baseline
        edited.tasks[0].steps[1].title = "Proofread"
        phone.capture(old: baseline, new: checked, now: start.addingTimeInterval(1))
        mac.capture(old: baseline, new: edited, now: start.addingTimeInterval(2))
        let phoneChange = try #require(phone.pending.first)
        let macChange = try #require(mac.pending.first)
        #expect(phone.pending.map(\.key.kind) == [.taskStep])
        #expect(mac.pending.map(\.key.kind) == [.taskStep])
        let zone = CKRecordZone.ID(zoneName: "Steps")
        let phoneRecord = try CloudRecordMapper.makeRecord(phoneChange, zone: zone)
        let macRecord = try CloudRecordMapper.makeRecord(macChange, zone: zone)
        let parent = try #require(phoneRecord["task"] as? CKRecord.Reference)
        #expect(parent.recordID.recordName == RecordKey(.task, task.id).name)
        let payload = try #require(phoneRecord["payload"] as? Data)
        let fields = try #require(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        #expect(fields["id"] as? String == task.steps[0].id.uuidString)
        #expect(fields["title"] as? String == "Draft")
        #expect(fields["isDone"] as? Bool == true)
        #expect(fields["order"] as? Double == 0)
        mac.receive(try CloudRecordMapper.entity(from: phoneRecord))
        phone.receive(try CloudRecordMapper.entity(from: macRecord))
        checked.tasks[0].steps[1].title = "Proofread"
        #expect(phone.project(onto: baseline).tasks == checked.tasks)
        #expect(mac.project(onto: baseline).tasks == checked.tasks)
    }

    @Test func deletingTaskTombstonesItsStepsIncludingAnOfflineAddition() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let step = TaskStep(title: "Draft", order: 0)
        let baseline = FocusStoreSnapshot(tasks: [TaskItem(title: "Report", createdAt: start, steps: [step])])
        var replica = SyncReplica(legacy: baseline)
        let deleted = FocusStoreSnapshot()
        replica.capture(old: baseline, new: deleted, now: start.addingTimeInterval(1))
        #expect(Set(replica.pending.map(\.key.kind)) == [.task, .taskStep])
        #expect(replica.pending.allSatisfy { $0.payload == nil })
        #expect(replica.project(onto: baseline).tasks.isEmpty)

        var offline = SyncReplica(legacy: baseline)
        var updated = baseline
        let newStep = TaskStep(title: "Review", order: 1)
        updated.tasks[0].steps.append(newStep)
        offline.capture(old: baseline, new: updated, now: start.addingTimeInterval(2))
        replica.receive(try #require(offline.pending.first { $0.key == RecordKey(.taskStep, newStep.id) }))
        #expect(replica.pending.count == 3)
        #expect(replica.pending.allSatisfy { $0.payload == nil })
    }

    @Test func movingOneStepDoesNotOverwriteAConcurrentEditToItsNeighbor() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let task = TaskItem(title: "Report", createdAt: start, steps: [
            TaskStep(title: "Draft", order: 0), TaskStep(title: "Review", order: 1)
        ])
        let baseline = FocusStoreSnapshot(tasks: [task])
        var phone = SyncReplica(legacy: baseline)
        var mac = SyncReplica(legacy: baseline)
        for entity in phone.pending { phone.receive(entity) }
        for entity in mac.pending { mac.receive(entity) }

        var edited = baseline
        edited.tasks[0].steps[0].title = "Write"
        mac.capture(old: baseline, new: edited, now: start.addingTimeInterval(1))
        var moved = baseline
        moved.tasks[0].steps.moveSteps(from: IndexSet(integer: 1), to: 0)
        phone.capture(old: baseline, new: moved, now: start.addingTimeInterval(2))
        let phoneChanges = phone.pending
        for change in mac.pending { phone.receive(change) }
        for change in phoneChanges { mac.receive(change) }
        #expect(phoneChanges.count == 1)
        #expect(phone.project(onto: baseline).tasks.first?.steps.map(\.title) == ["Review", "Write"])
        #expect(mac.project(onto: baseline).tasks.first?.steps.map(\.title) == ["Review", "Write"])
    }

    @Test @MainActor func repeatingTheSameOccurrenceAfterUndoRestoresItsStableSteps() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = ManualFocusClock(initialDate: start)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let task = try #require(engine.addTask(
            title: "Report", repeatRule: TaskRepeatRule(.daily),
            steps: [TaskStep(title: "Draft", isDone: true, order: 0)]
        ))
        let baseline = try #require(try store.load())
        var replica = SyncReplica(legacy: baseline)
        engine.completeTask(task.id)
        let completed = try #require(try store.load())
        let next = try #require(engine.incompleteTasks.first)
        let step = try #require(next.steps.first)
        #expect(step.id != task.steps.first?.id)
        #expect(!step.isDone)
        replica.capture(old: baseline, new: completed, now: start)

        engine.undoTaskCompletion()
        let undone = try #require(try store.load())
        replica.capture(old: completed, new: undone, now: start)
        let stepUndo = try #require(replica.pending.first { $0.key == RecordKey(.taskStep, step.id) })
        let record = try CloudRecordMapper.makeRecord(stepUndo, zone: CKRecordZone.ID(zoneName: "Steps"))
        #expect(try CloudRecordMapper.entity(from: record).isRecurrenceUndo == true)

        engine.completeTask(task.id)
        let repeated = try #require(try store.load())
        replica.capture(old: undone, new: repeated, now: start)
        #expect(replica.project(onto: repeated).tasks.first { $0.id == next.id }?.steps == [step])
    }
}
