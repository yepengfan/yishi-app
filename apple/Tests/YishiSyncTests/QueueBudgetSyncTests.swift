import CloudKit
import Foundation
import Testing
import YishiCore
@testable import YishiSync

struct QueueBudgetSyncTests {
    private struct LegacyQueueHeader: Codable {
        let id: UUID
        var name: String
        let cadence: BudgetCadence
        let accent: QueueAccentToken
        let createdAt: Date
    }

    @Test func legacyQueueUpdatePreservesDisabledBudget() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let legacy = LegacyQueueHeader(
            id: UUID(), name: "Practice", cadence: .weekly(targetMinutes: 75), accent: .sage, createdAt: now
        )
        let key = RecordKey(.queue, legacy.id)
        let zone = CKRecordZone.ID(zoneName: "Queues")
        let legacyPayload = try JSONEncoder().encode(legacy)
        let empty = FocusStoreSnapshot()
        let legacyEntity = SyncEntity(
            key: key, modifiedAt: now.timeIntervalSince1970,
            payload: try SyncPayload(kind: .queue, data: legacyPayload)
        )
        var replica = SyncReplica(legacy: empty)
        replica.receive(legacyEntity)
        let original = replica.project(onto: empty)
        #expect(original.queues.first?.hasBudget == true)

        var disabled = original
        disabled.queues[0].hasBudget = false
        replica.capture(old: original, new: disabled, now: now)
        let disabledEntity = try #require(replica.pending.first)
        let base = try CloudRecordMapper.makeRecord(disabledEntity, zone: zone)

        let serverPayload = try #require(base["payload"] as? Data)
        var oldClientQueue = try JSONDecoder().decode(LegacyQueueHeader.self, from: serverPayload)
        #expect(oldClientQueue.id == legacy.id)
        #expect(oldClientQueue.cadence == .weekly(targetMinutes: 75))
        oldClientQueue.name = "Piano practice"
        let oldClientPayload = try JSONEncoder().encode(oldClientQueue)
        let update = SyncEntity(
            key: key, modifiedAt: now.timeIntervalSince1970 + 1,
            payload: try SyncPayload(kind: .queue, data: oldClientPayload)
        )
        let patched = try CloudRecordMapper.makeRecord(update, zone: zone, base: base)
        let patchedData = try #require(patched["payload"] as? Data)
        let patchedFields = try #require(JSONSerialization.jsonObject(with: patchedData) as? [String: Any])
        #expect(patchedFields["name"] as? String == "Piano practice")
        #expect(patchedFields["budgetDisabled"] as? Bool == true)

        replica.receive(try CloudRecordMapper.entity(from: patched))
        let afterLegacyUpdate = replica.project(onto: empty)
        let queue = try #require(afterLegacyUpdate.queues.first)
        #expect(queue.id == legacy.id)
        #expect(queue.name == oldClientQueue.name)
        #expect(queue.cadence == legacy.cadence)
        #expect(!queue.hasBudget)

        let local = try JSONEncoder().encode(afterLegacyUpdate)
        let reloaded = try JSONDecoder().decode(FocusStoreSnapshot.self, from: local)
        #expect(reloaded.queues == afterLegacyUpdate.queues)

        var enabled = reloaded
        enabled.queues[0].hasBudget = true
        replica.capture(old: reloaded, new: enabled, now: now.addingTimeInterval(2))
        let enabledEntity = try #require(replica.pending.first)
        let restored = try CloudRecordMapper.makeRecord(enabledEntity, zone: zone, base: patched)
        replica.receive(try CloudRecordMapper.entity(from: restored))
        #expect(replica.project(onto: empty).queues == enabled.queues)
    }
}
