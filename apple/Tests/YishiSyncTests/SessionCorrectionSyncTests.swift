import CloudKit
import Foundation
import Testing
@testable import YishiCore
@testable import YishiSync

struct SessionCorrectionSyncTests {
    private let start = Date(timeIntervalSince1970: 1_800_018_000)
    private var session: FocusSession {
        FocusSession(
            taskID: item.id, taskTitle: "DDIA", startedAt: start, endedAt: start.addingTimeInterval(13_500),
            plannedSeconds: 3000, actualSeconds: 12_900, outcome: .completed, queueID: queueID, queueItemID: item.id,
            pauses: [FocusPause(startedAt: start.addingTimeInterval(600), endedAt: start.addingTimeInterval(1200))]
        )
    }
    private let item = QueueItem(title: "DDIA", spentSeconds: 12_900)
    private let queueID = UUID()

    /// Both devices start with the same session.
    private struct Devices {
        let snapshot: FocusStoreSnapshot
        var phone: SyncReplica
        var mac: SyncReplica
    }

    private func devices() -> Devices {
        let queue = BudgetedQueue(
            id: queueID, name: "Books", cadence: .daily(targetMinutes: 60), items: [item], createdAt: start
        )
        let snapshot = FocusStoreSnapshot(queues: [queue], sessions: [session])
        return Devices(snapshot: snapshot, phone: SyncReplica(legacy: snapshot), mac: SyncReplica(legacy: snapshot))
    }

    private func changed(_ snapshot: FocusStoreSnapshot, minutes: Double) -> FocusStoreSnapshot {
        var snapshot = snapshot
        snapshot.sessions[0] = snapshot.sessions[0].ending(.at(start.addingTimeInterval(minutes * 60)))
        return snapshot
    }

    private func entity(_ replica: SyncReplica, _ id: UUID) throws -> SyncEntity {
        try #require(replica.entities[RecordKey(.focusSession, id)])
    }

    @Test func aCorrectedEndReachesTheOtherDeviceWithItsQueueTime() throws {
        let devices = devices()
        var (phone, mac) = (devices.phone, devices.mac)
        let snapshot = devices.snapshot
        let id = snapshot.sessions[0].id
        phone.capture(old: snapshot, new: changed(snapshot, minutes: 60), now: start.addingTimeInterval(20_000))
        let record = try CloudRecordMapper.makeRecord(try entity(phone, id), zone: CKRecordZone.ID(zoneName: "Test"))
        mac.receive(try CloudRecordMapper.entity(from: record))
        let result = mac.project(onto: snapshot)
        #expect(result.sessions.map(\.actualSeconds) == [3000])
        #expect(result.sessions.first?.pauses == session.pauses)
        #expect(result.queues.first?.items.first?.spentSeconds == 3000)
    }

    @Test(arguments: [true, false])
    func aDeletionWinsAgainstAnEditOnTheOtherDevice(editIsLater: Bool) throws {
        let devices = devices()
        var (phone, mac) = (devices.phone, devices.mac)
        let snapshot = devices.snapshot
        let id = snapshot.sessions[0].id
        var deleted = snapshot
        deleted.sessions = []
        let edited = start.addingTimeInterval(editIsLater ? 30_000 : 20_000)
        phone.capture(old: snapshot, new: changed(snapshot, minutes: 60), now: edited)
        mac.capture(old: snapshot, new: deleted, now: start.addingTimeInterval(25_000))
        let (edit, deletion) = (try entity(phone, id), try entity(mac, id))
        phone.receive(deletion)
        mac.receive(edit)
        for replica in [phone, mac] {
            let result = replica.project(onto: snapshot)
            #expect(result.sessions.isEmpty)
            #expect(result.queues.first?.items.first?.spentSeconds == 0)
        }
    }

    @Test func theLaterOfTwoEditsStays() throws {
        let devices = devices()
        var (phone, mac) = (devices.phone, devices.mac)
        let snapshot = devices.snapshot
        let id = snapshot.sessions[0].id
        phone.capture(old: snapshot, new: changed(snapshot, minutes: 60), now: start.addingTimeInterval(20_000))
        mac.capture(old: snapshot, new: changed(snapshot, minutes: 90), now: start.addingTimeInterval(20_010))
        let (first, second) = (try entity(phone, id), try entity(mac, id))
        phone.receive(second)
        mac.receive(first)
        #expect(phone.project(onto: snapshot).sessions.map(\.actualSeconds) == [4800])
        #expect(mac.project(onto: snapshot).sessions.map(\.actualSeconds) == [4800])
    }

    @MainActor
    @Test func aHeldDeletionIsNotSent() throws {
        let devices = devices()
        var phone = devices.phone
        let snapshot = devices.snapshot
        let store = InMemoryFocusStore(initialSnapshot: snapshot)
        let clock = ManualFocusClock(initialDate: start.addingTimeInterval(20_000))
        let engine = PomodoroEngine(clock: clock, store: store)
        engine.deleteSession(snapshot.sessions[0].id)
        let held = try #require(try store.load())
        let before = phone.pending
        phone.capture(old: snapshot, new: held, now: clock.now())
        #expect(phone.pending == before)
        engine.finishDeletion()
        phone.capture(old: held, new: try #require(try store.load()), now: clock.now())
        #expect(try entity(phone, snapshot.sessions[0].id).payload == nil)
    }
}
