import CloudKit
import Foundation
import Testing
import YishiCore
@testable import YishiSync

struct NestedStepSyncTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let zone = CKRecordZone.ID(zoneName: "Steps")

    private func settled(_ snapshot: FocusStoreSnapshot) -> SyncReplica {
        var replica = SyncReplica(legacy: snapshot)
        for entity in replica.pending { replica.receive(entity) }
        return replica
    }

    private func readingQueue(steps: [TaskStep]) -> (FocusStoreSnapshot, QueueItem) {
        let item = QueueItem(title: "DDIA", createdAt: start, steps: steps)
        let queue = BudgetedQueue(name: "Reading", cadence: .weekly(targetMinutes: 120), items: [item], createdAt: start)
        return (FocusStoreSnapshot(queues: [queue]), item)
    }

    @Test func queueItemStepsRoundTripWithTheirOwnReferenceNotesAndParent() throws {
        let chapter = TaskStep(title: "Chapter 5", order: 0, notes: "Replication lag")
        let section = TaskStep(title: "5.2", order: 0, parentID: chapter.id)
        let (baseline, item) = readingQueue(steps: [chapter, section])
        let replica = SyncReplica(legacy: baseline)
        let entity = try #require(replica.pending.first { $0.key == RecordKey(.taskStep, section.id) })
        let record = try CloudRecordMapper.makeRecord(entity, zone: zone)
        #expect(record["task"] == nil)
        let owner = try #require(record["queueItem"] as? CKRecord.Reference)
        #expect(owner.recordID.recordName == RecordKey(.queueItem, item.id).name)
        let payload = try #require(record["payload"] as? Data)
        let fields = try #require(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        #expect(fields["queueItemID"] as? String == item.id.uuidString)
        #expect(fields["parentStepID"] as? String == chapter.id.uuidString)
        #expect(fields["taskID"] == nil)

        var mac = SyncReplica(legacy: FocusStoreSnapshot())
        for entity in replica.pending {
            mac.receive(try CloudRecordMapper.entity(from: CloudRecordMapper.makeRecord(entity, zone: zone)))
        }
        let projected = mac.project(onto: FocusStoreSnapshot())
        #expect(projected.queues.first?.items.first?.steps == [chapter, section].orderedSteps())
        #expect(projected.queues.first?.items.first?.nextStep?.title == "5.2")
    }

    @Test func taskStepRecordsNeverGainTheQueueItemField() throws {
        let step = TaskStep(title: "Draft", order: 0)
        let task = TaskItem(title: "Report", createdAt: start, steps: [step])
        let replica = SyncReplica(legacy: FocusStoreSnapshot(tasks: [task]))
        let entity = try #require(replica.pending.first { $0.key.kind == .taskStep })
        let record = try CloudRecordMapper.makeRecord(entity, zone: zone)
        #expect(!record.allKeys().contains("queueItem"))
        #expect(!record.changedKeys().contains("queueItem"))

        let tombstone = SyncEntity(key: entity.key, modifiedAt: 2, payload: nil)
        let deleted = try CloudRecordMapper.makeRecord(tombstone, zone: zone, base: record)
        #expect(deleted["task"] == nil)
        #expect(!deleted.changedKeys().contains("queueItem"))
    }

    @Test func aStepRecordWithAMismatchedOwnerReferenceIsRejected() throws {
        let step = TaskStep(title: "5.1", order: 0)
        let (baseline, _) = readingQueue(steps: [step])
        let replica = SyncReplica(legacy: baseline)
        let entity = try #require(replica.pending.first { $0.key.kind == .taskStep })
        let record = try CloudRecordMapper.makeRecord(entity, zone: zone)
        let other = CKRecord.ID(recordName: RecordKey(.queueItem, UUID()).name, zoneID: zone)
        record["queueItem"] = CKRecord.Reference(recordID: other, action: .none)
        #expect(throws: (any Error).self) { try CloudRecordMapper.entity(from: record) }
    }

    @Test func legacyStepRecordsDecodeAsTopLevelStepsWithoutNotes() throws {
        let task = TaskItem(title: "Report", createdAt: start)
        let stepID = UUID()
        let record = CKRecord(recordType: "TaskStep", recordID: CKRecord.ID(
            recordName: RecordKey(.taskStep, stepID).name, zoneID: zone
        ))
        record["modifiedAt"] = 1.0
        record["revision"] = UUID().uuidString
        record["isDeleted"] = 0
        record["payload"] = Data("""
        {"id":"\(stepID.uuidString)","taskID":"\(task.id.uuidString)","title":"Draft","isDone":false,"order":0}
        """.utf8)
        let owner = CKRecord.ID(recordName: RecordKey(.task, task.id).name, zoneID: zone)
        record["task"] = CKRecord.Reference(recordID: owner, action: .none)
        var replica = settled(FocusStoreSnapshot(tasks: [task]))
        replica.receive(try CloudRecordMapper.entity(from: record))
        let projected = replica.project(onto: FocusStoreSnapshot())
        #expect(projected.tasks.first?.steps == [TaskStep(id: stepID, title: "Draft", order: 0)])
    }

    @Test func clearingNotesRemovesThemFromTheServerPayload() throws {
        let step = TaskStep(title: "Draft", order: 0, notes: "Old notes")
        let task = TaskItem(title: "Report", createdAt: start, steps: [step])
        let baseline = FocusStoreSnapshot(tasks: [task])
        var replica = settled(baseline)
        let server = try CloudRecordMapper.makeRecord(
            try #require(SyncReplica(legacy: baseline).pending.first { $0.key.kind == .taskStep }), zone: zone
        )
        var cleared = baseline
        cleared.tasks[0].steps[0].notes = ""
        replica.capture(old: baseline, new: cleared, now: start.addingTimeInterval(1))
        let change = try #require(replica.pending.first)
        let record = try CloudRecordMapper.makeRecord(change, zone: zone, base: server)
        let payload = try #require(record["payload"] as? Data)
        let fields = try #require(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        #expect(fields["notes"] == nil)
        #expect(fields["title"] as? String == "Draft")
    }

    @Test func aChildAddedWhileItsParentIsDeletedElsewhereIsTombstonedOnBothDevices() throws {
        let parent = TaskStep(title: "Charts", order: 0)
        let task = TaskItem(title: "Report", createdAt: start, steps: [parent])
        let baseline = FocusStoreSnapshot(tasks: [task])
        var phone = settled(baseline)
        var mac = settled(baseline)

        var deleted = baseline
        deleted.tasks[0].steps.deleteStep(parent.id)
        phone.capture(old: baseline, new: deleted, now: start.addingTimeInterval(1))
        var added = baseline
        added.tasks[0].steps.appendStepTitles(["Defect rate"], under: parent.id)
        let child = try #require(added.tasks[0].steps.children(of: parent.id).first)
        mac.capture(old: baseline, new: added, now: start.addingTimeInterval(2))

        let phoneChanges = phone.pending
        for change in mac.pending { phone.receive(change) }
        for change in phoneChanges { mac.receive(change) }
        for change in mac.pending { phone.receive(change) }

        for replica in [phone, mac] {
            #expect(replica.project(onto: baseline).tasks.first?.steps == [])
        }
        let macChild = try #require(mac.pending.first { $0.key == RecordKey(.taskStep, child.id) })
        #expect(macChild.payload == nil)
        #expect(!phone.project(onto: baseline).tasks.contains { $0.steps.contains { $0.parentID != nil } })
    }

    @Test func deletingAQueueItemTombstonesItsStepsIncludingAnOfflineAddition() throws {
        let step = TaskStep(title: "Chapter 1", order: 0)
        let (baseline, item) = readingQueue(steps: [step])
        var phone = settled(baseline)
        var deleted = baseline
        deleted.queues[0].items.removeAll()
        phone.capture(old: baseline, new: deleted, now: start.addingTimeInterval(1))
        #expect(Set(phone.pending.map(\.key.kind)) == [.queueItem, .taskStep])
        #expect(phone.pending.allSatisfy { $0.payload == nil })

        var offline = settled(baseline)
        var updated = baseline
        updated.queues[0].items[0].steps.appendStepTitles(["Chapter 2"])
        offline.capture(old: baseline, new: updated, now: start.addingTimeInterval(2))
        let addition = try #require(offline.pending.first)
        phone.receive(addition)
        let tombstone = try #require(phone.pending.first { $0.key == addition.key })
        #expect(tombstone.payload == nil)
        #expect(phone.project(onto: baseline).queues.first?.items.contains { $0.id == item.id } == false)
    }

    @Test func aChildThatArrivesBeforeItsParentWaitsHiddenInsteadOfBecomingTopLevel() throws {
        let parent = TaskStep(title: "Charts", order: 0)
        let child = TaskStep(title: "Lead time", order: 0, parentID: parent.id)
        let task = TaskItem(title: "Report", createdAt: start, steps: [parent, child])
        let source = SyncReplica(legacy: FocusStoreSnapshot(tasks: [task]))
        var receiver = SyncReplica(legacy: FocusStoreSnapshot())
        let byKey = Dictionary(uniqueKeysWithValues: source.pending.map { ($0.key, $0) })
        receiver.receive(try #require(byKey[RecordKey(.task, task.id)]))
        receiver.receive(try #require(byKey[RecordKey(.taskStep, child.id)]))
        #expect(receiver.project(onto: FocusStoreSnapshot()).tasks.first?.steps == [])
        receiver.receive(try #require(byKey[RecordKey(.taskStep, parent.id)]))
        #expect(receiver.project(onto: FocusStoreSnapshot()).tasks.first?.steps.count == 2)
    }

    @Test func concurrentIndentsThatFormALoopStillShowEveryStep() throws {
        let first = TaskStep(title: "A", order: 0)
        let second = TaskStep(title: "B", order: 1)
        let task = TaskItem(title: "Report", createdAt: start, steps: [first, second])
        let baseline = FocusStoreSnapshot(tasks: [task])
        var phone = settled(baseline)
        var mac = settled(baseline)
        var underFirst = baseline
        underFirst.tasks[0].steps[1].parentID = first.id
        var underSecond = baseline
        underSecond.tasks[0].steps[0].parentID = second.id
        phone.capture(old: baseline, new: underFirst, now: start.addingTimeInterval(1))
        mac.capture(old: baseline, new: underSecond, now: start.addingTimeInterval(1))
        let phoneChanges = phone.pending
        for change in mac.pending { phone.receive(change) }
        for change in phoneChanges { mac.receive(change) }
        let phoneSteps = try #require(phone.project(onto: baseline).tasks.first?.steps)
        #expect(phoneSteps.count == 2)
        #expect(phoneSteps.topLevelSteps.count == 1)
        #expect(phoneSteps == mac.project(onto: baseline).tasks.first?.steps)
    }

    @Test @MainActor func repeatingKeepsTheTreeWithEveryStepUnchecked() throws {
        let clock = ManualFocusClock(initialDate: start)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let parent = TaskStep(title: "Charts", isDone: true, order: 0, notes: "Q1 and Q2")
        let child = TaskStep(title: "Lead time", isDone: true, order: 0, parentID: parent.id)
        let task = try #require(engine.addTask(title: "Report", repeatRule: TaskRepeatRule(.daily), steps: [parent, child]))
        engine.completeTask(task.id)
        let next = try #require(engine.incompleteTasks.first)
        let nextParent = try #require(next.steps.topLevelSteps.first)
        #expect(nextParent.id != parent.id)
        #expect(nextParent.notes == "Q1 and Q2")
        #expect(next.steps.children(of: nextParent.id).map(\.title) == ["Lead time"])
        #expect(next.steps.allSatisfy { !$0.isDone })
    }
}
