import CloudKit
import Foundation
import Testing
import YishiCore
@testable import YishiSync

struct SyncReplicaTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func recordTypesRoundTripAndCurrentPreferencesStayLocal() throws {
        let task = TaskItem(title: "Plan", createdAt: start)
        let item = QueueItem(title: "Read", createdAt: start)
        let queue = BudgetedQueue(name: "Books", cadence: .daily(targetMinutes: 15), items: [item], createdAt: start)
        let session = makeSession(queue: queue, item: item, seconds: 10)
        let source = FocusStoreSnapshot(
            tasks: [task], queues: [queue], sessions: [session], selectedTaskID: task.id, hiddenCalendarIDs: ["private"]
        )
        let replica = SyncReplica(legacy: source)
        let zone = CKRecordZone.ID(zoneName: "Test")
        var receiver = SyncReplica(legacy: FocusStoreSnapshot())
        for entity in replica.pending {
            let cloud = try CloudRecordMapper.makeRecord(entity, zone: zone)
            receiver.receive(try CloudRecordMapper.entity(from: cloud))
        }
        let synced = receiver.project(onto: FocusStoreSnapshot())
        #expect(Set(replica.pending.map(\.key.kind)) == [.task, .queue, .queueItem, .focusSession])
        #expect(synced.tasks == [task])
        #expect(synced.sessions == [session])
        #expect(synced.queues.first?.items.first?.spentSeconds == 10)
        #expect(synced.selectedTaskID == nil)
        #expect(synced.hiddenCalendarIDs.isEmpty)
    }

    @Test func firstSyncUnionsUUIDsAndRetriesAreIdempotent() {
        let phone = TaskItem(title: "Phone", createdAt: start)
        let mac = TaskItem(title: "Mac", createdAt: start)
        let phoneSnapshot = FocusStoreSnapshot(tasks: [phone])
        let macSnapshot = FocusStoreSnapshot(tasks: [mac])
        var phoneReplica = SyncReplica(legacy: phoneSnapshot)
        var macReplica = SyncReplica(legacy: macSnapshot)
        let phoneChanges = phoneReplica.pending
        let macChanges = macReplica.pending
        for change in macChanges + macChanges { phoneReplica.receive(change) }
        for change in phoneChanges + phoneChanges { macReplica.receive(change) }
        #expect(Set(phoneReplica.project(onto: phoneSnapshot).tasks) == [phone, mac])
        #expect(Set(macReplica.project(onto: macSnapshot).tasks) == [phone, mac])
    }

    @Test func editsUseLatestTimestampAndTombstoneWinsAgainstLaterEdit() throws {
        let task = TaskItem(title: "Original", createdAt: start)
        let old = FocusStoreSnapshot(tasks: [task])
        var phone = SyncReplica(legacy: old)
        var mac = SyncReplica(legacy: old)
        var edited = old
        edited.tasks[0].title = "New"
        phone.capture(old: old, new: edited, now: start.addingTimeInterval(2))
        mac.receive(try #require(phone.pending.first))
        #expect(mac.project(onto: old).tasks.first?.title == "New")
        mac.capture(old: edited, new: FocusStoreSnapshot(), now: start.addingTimeInterval(3))
        var later = edited
        later.tasks[0].title = "Later"
        phone.capture(old: edited, new: later, now: start.addingTimeInterval(30))
        mac.receive(try #require(phone.pending.first))
        phone.receive(try #require(mac.pending.first))
        #expect(mac.project(onto: old).tasks.isEmpty)
        #expect(phone.project(onto: old).tasks.isEmpty)
    }

    @Test func legacyTimeSurvivesAndSettledTimeDoesNotDirtyQueueItem() throws {
        var item = QueueItem(title: "Read", spentSeconds: 90, createdAt: start)
        let queue = BudgetedQueue(name: "Books", cadence: .daily(targetMinutes: 10), items: [item], createdAt: start)
        let prior = makeSession(queue: queue, item: item, seconds: 60)
        let old = FocusStoreSnapshot(queues: [queue], sessions: [prior])
        var replica = SyncReplica(legacy: old)
        for entity in replica.pending { replica.receive(entity) }
        let newSession = makeSession(queue: queue, item: item, seconds: 30)
        var next = old
        item.spentSeconds = 120
        next.queues[0].items = [item]
        next.sessions.append(newSession)
        replica.capture(old: old, new: next, now: start.addingTimeInterval(30))
        #expect(replica.pending.map(\.key.kind) == [.focusSession])
        #expect(replica.project(onto: next).queues.first?.items.first?.spentSeconds == 120)
        let withoutHistory = FocusStoreSnapshot(queues: [queue])
        let migrated = SyncReplica(legacy: withoutHistory)
        #expect(migrated.project(onto: FocusStoreSnapshot()).queues.first?.items.first?.spentSeconds == 90)
    }

    @Test func mappingPreservesUnknownFieldsAndNewerSchemaWhileClearingKnownOptional() throws {
        let task = TaskItem(title: "Old", deadline: start, createdAt: start)
        let old = FocusStoreSnapshot(tasks: [task])
        var replica = SyncReplica(legacy: old)
        let zone = CKRecordZone.ID(zoneName: "Test")
        let server = try CloudRecordMapper.makeRecord(#require(replica.pending.first), zone: zone)
        server["future"] = "preserve"
        server["schemaVersion"] = 3
        let payload = try #require(server["payload"] as? Data)
        var fields = try #require(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        fields["futureTaskField"] = ["interval": 3]
        server["payload"] = try JSONSerialization.data(withJSONObject: fields)
        var edited = old
        edited.tasks[0].title = "Edited"
        edited.tasks[0].deadline = nil
        replica.capture(old: old, new: edited, now: start.addingTimeInterval(5))
        let result = try CloudRecordMapper.makeRecord(#require(replica.pending.first), zone: zone, base: server)
        let merged = try #require(result["payload"] as? Data)
        let mergedFields = try #require(JSONSerialization.jsonObject(with: merged) as? [String: Any])
        #expect(result["future"] as? String == "preserve")
        #expect(result["schemaVersion"] as? Int == 3)
        #expect(mergedFields["futureTaskField"] as? [String: Int] == ["interval": 3])
        #expect(mergedFields["deadline"] == nil)
        #expect(mergedFields["title"] as? String == "Edited")
    }

    @Test func taskReminderFieldsSurviveReplicationAndCanBeCleared() throws {
        let legacy = TaskItem(title: "Report", deadline: start, createdAt: start)
        let old = FocusStoreSnapshot(tasks: [legacy])
        var sender = SyncReplica(legacy: old)
        var receiver = SyncReplica(legacy: FocusStoreSnapshot())
        let zone = CKRecordZone.ID(zoneName: "Test")
        let record = try CloudRecordMapper.makeRecord(#require(sender.pending.first), zone: zone)
        receiver.receive(try CloudRecordMapper.entity(from: record))
        #expect(receiver.project(onto: old).tasks.first?.isDueAllDay == false)
        #expect(receiver.project(onto: old).tasks.first?.reminder == nil)

        var updated = old
        updated.tasks[0].isDueAllDay = true
        updated.tasks[0].reminder = .dayAtNine
        sender.capture(old: old, new: updated, now: start.addingTimeInterval(1))
        let edited = try CloudRecordMapper.makeRecord(#require(sender.pending.first), zone: zone, base: record)
        receiver.receive(try CloudRecordMapper.entity(from: edited))
        #expect(receiver.project(onto: old).tasks == updated.tasks)

        var cleared = updated
        cleared.tasks[0].deadline = nil
        cleared.tasks[0].isDueAllDay = false
        cleared.tasks[0].reminder = nil
        sender.capture(old: updated, new: cleared, now: start.addingTimeInterval(2))
        let result = try CloudRecordMapper.makeRecord(#require(sender.pending.first), zone: zone, base: edited)
        receiver.receive(try CloudRecordMapper.entity(from: result))
        #expect(receiver.project(onto: old).tasks == cleared.tasks)
        #expect(result["schemaVersion"] as? Int == 1)
    }

    @Test func tombstonesRemoveKnownPayloadAndKeepUnknownFields() throws {
        let task = TaskItem(title: "Delete me", createdAt: start)
        let old = FocusStoreSnapshot(tasks: [task])
        var replica = SyncReplica(legacy: old)
        let zone = CKRecordZone.ID(zoneName: "Test")
        let server = try CloudRecordMapper.makeRecord(#require(replica.pending.first), zone: zone)
        let data = try #require(server["payload"] as? Data)
        var fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        fields["future"] = "keep"
        server["payload"] = try JSONSerialization.data(withJSONObject: fields)
        replica.capture(old: old, new: FocusStoreSnapshot(), now: start.addingTimeInterval(4))
        let tombstone = try CloudRecordMapper.makeRecord(#require(replica.pending.first), zone: zone, base: server)
        let remaining = try #require(tombstone["payload"] as? Data)
        let merged = try #require(JSONSerialization.jsonObject(with: remaining) as? [String: String])
        #expect(tombstone["isDeleted"] as? Int == 1)
        #expect(merged == ["future": "keep"])
    }

    private func makeSession(queue: BudgetedQueue, item: QueueItem, seconds: Double) -> FocusSession {
        FocusSession(
            taskID: item.id, taskTitle: item.title, startedAt: start, endedAt: start.addingTimeInterval(seconds),
            plannedSeconds: 60, actualSeconds: seconds, outcome: .completed, queueID: queue.id, queueItemID: item.id
        )
    }
}
