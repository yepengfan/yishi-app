import CloudKit
import Foundation
import Testing
import YishiCore
@testable import YishiSync

@MainActor
struct SyncFocusStoreTests {
    @Test func checklistUpgradeResetsCursorsAndPreservesTheExistingOutbox() throws {
        let path = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: path.deletingLastPathComponent()) }
        let task = TaskItem(title: "Awaiting upload", createdAt: Date(timeIntervalSince1970: 1_800_000_000))
        let snapshot = FocusStoreSnapshot(tasks: [task])
        let store = SyncFocusStore(fileURL: path)
        try store.save(snapshot)
        let pending = store.pending
        let cursor = CloudCatchUpCursor(database: Data([1]), zone: Data([2]))
        _ = try store.receive([], catchUpCursor: cursor)
        var fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: path)) as? [String: Any])
        fields.removeValue(forKey: "cloudRecordTypeVersion")
        try JSONSerialization.data(withJSONObject: fields).write(to: path)

        let reopened = SyncFocusStore(fileURL: path)
        #expect(reopened.load() == snapshot)
        #expect(reopened.pending == pending)
        #expect(reopened.catchUpCursor == CloudCatchUpCursor())
    }

    @Test func queueItemStepUpgradeRefetchesRecordsSkippedByVersionOne() throws {
        let path = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: path.deletingLastPathComponent()) }
        let store = SyncFocusStore(fileURL: path)
        try store.save(FocusStoreSnapshot(tasks: [TaskItem(title: "Report", createdAt: Date(timeIntervalSince1970: 1))]))
        _ = try store.receive([], catchUpCursor: CloudCatchUpCursor(database: Data([1]), zone: Data([2])))
        var fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: path)) as? [String: Any])
        #expect(fields["cloudRecordTypeVersion"] as? Int == 2)
        fields["cloudRecordTypeVersion"] = 1
        try JSONSerialization.data(withJSONObject: fields).write(to: path)

        let reopened = SyncFocusStore(fileURL: path)
        #expect(reopened.catchUpCursor == CloudCatchUpCursor())
        #expect(reopened.state == nil)
    }

    @Test func activeTimerStaysInTheLocalSnapshotOutsideTheReplica() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = ManualFocusClock(initialDate: now)
        let path = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: path.deletingLastPathComponent()) }
        let store = SyncFocusStore(fileURL: path, clock: clock)
        let phone = PomodoroEngine(clock: clock, store: store)
        let task = try #require(phone.addTask(title: "Local"))
        let idleSnapshot = try #require(store.load())
        let idleOutbox = store.pending

        phone.openTimer(for: .task(task.id))
        phone.startFocus()
        let active = try #require(phone.activeSession)
        let activeSnapshot = try #require(store.load())
        #expect(activeSnapshot != idleSnapshot)
        #expect(store.pending == idleOutbox)

        let idleReplica = SyncReplica(legacy: idleSnapshot)
        let activeReplica = SyncReplica(legacy: activeSnapshot)
        #expect(activeReplica.pending.map(\.key) == idleReplica.pending.map(\.key))
        #expect(activeReplica.pending.map(\.payload) == idleReplica.pending.map(\.payload))

        let remote = TaskItem(title: "Remote", createdAt: now)
        let inbound = SyncReplica(legacy: FocusStoreSnapshot(tasks: [remote])).pending
        #expect(try store.receive(inbound))
        let reopenedStore = SyncFocusStore(fileURL: path, clock: clock)
        let reopenedPhone = PomodoroEngine(clock: clock, store: reopenedStore)
        #expect(reopenedPhone.tasks.contains(remote))
        #expect(reopenedPhone.activeSession == active)

        let emptySnapshot = FocusStoreSnapshot()
        var otherReplica = SyncReplica(legacy: emptySnapshot)
        for change in activeReplica.pending { otherReplica.receive(change) }
        let otherStore = InMemoryFocusStore(initialSnapshot: otherReplica.project(onto: emptySnapshot))
        let otherDevice = PomodoroEngine(clock: clock, store: otherStore)
        #expect(otherDevice.tasks == [task])
        #expect(otherDevice.activeSession == nil)
        #expect(otherDevice.phase == .ready)
    }

    @Test func snapshotMigrationAndOutboxSurviveRelaunch() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = ManualFocusClock(initialDate: now)
        let path = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: path.deletingLastPathComponent()) }
        let legacy = LocalFocusStore(fileURL: path)
        let task = TaskItem(title: "Already stored", createdAt: now)
        try legacy.save(FocusStoreSnapshot(tasks: [task], selectedTaskID: task.id, hiddenCalendarIDs: ["local"]))

        let store = SyncFocusStore(fileURL: path, clock: clock)
        #expect(try store.bind(to: "same-account"))
        #expect(store.pending.map(\.key.id) == [task.id])
        _ = try store.receive(store.pending)
        let engine = PomodoroEngine(clock: clock, store: store)
        clock.advance(by: 1)
        engine.deleteTask(task.id)
        engine.finishDeletion()

        let reopened = SyncFocusStore(fileURL: path, clock: clock)
        #expect(try !reopened.bind(to: "different-account"))
        #expect(try reopened.bind(to: "same-account"))
        #expect(reopened.load()?.tasks.isEmpty == true)
        #expect(reopened.load()?.hiddenCalendarIDs == ["local"])
        let tombstone = try #require(reopened.pending.first)
        #expect(tombstone.key.id == task.id)
        #expect(tombstone.payload == nil)
        #expect(try LocalFocusStore(fileURL: path).load()?.tasks.isEmpty == true)
    }

    @Test func remoteReloadLeavesRunningTimerAndLocalSelectionAlone() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = ManualFocusClock(initialDate: now)
        let path = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: path.deletingLastPathComponent()) }
        let task = TaskItem(title: "Local", createdAt: now)
        let local = LocalFocusStore(fileURL: path)
        try local.save(FocusStoreSnapshot(tasks: [task], selectedTaskID: task.id, hiddenCalendarIDs: ["local"]))
        let store = SyncFocusStore(fileURL: path, clock: clock)
        let engine = PomodoroEngine(clock: clock, store: store)
        engine.startFocus()
        let active = try #require(engine.activeSession)
        #expect(!store.pending.contains { $0.key.kind == .focusSession })

        let remote = TaskItem(title: "Remote", createdAt: now.addingTimeInterval(2))
        let replica = SyncReplica(legacy: FocusStoreSnapshot(tasks: [remote], selectedTaskID: remote.id))
        #expect(try store.receive(replica.pending))
        try engine.reloadStoredEntities()
        #expect(engine.activeSession == active)
        #expect(engine.selectedTaskID == task.id)
        #expect(engine.hiddenCalendarIDs == ["local"])
        #expect(Set(engine.tasks) == [task, remote])

        clock.advance(by: 90)
        let session = try #require(engine.finishSession(outcome: .interrupted))
        #expect(store.pending.contains { $0.key.kind == .focusSession && $0.key.id == session.id })
    }

    @Test func logAndContinuePersistsSessionWhenRemoteDeletionLeavesNoNextTarget() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = ManualFocusClock(initialDate: now)
        let path = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: path.deletingLastPathComponent()) }
        let task = TaskItem(title: "Running", createdAt: now)
        let initial = FocusStoreSnapshot(tasks: [task], selectedTaskID: task.id)
        try LocalFocusStore(fileURL: path).save(initial)
        let store = SyncFocusStore(fileURL: path, clock: clock)
        let engine = PomodoroEngine(clock: clock, store: store)
        engine.startFocus()

        clock.advance(by: 60)
        var remote = SyncReplica(legacy: initial)
        remote.capture(old: initial, new: FocusStoreSnapshot(), now: clock.now())
        _ = try store.receive(remote.pending)
        try engine.reloadStoredEntities()
        let session = try #require(engine.logAndContinueFocus())
        #expect(store.load()?.sessions == [session])
        #expect(engine.phase == .ready)
    }

    @Test(arguments: [CKDatabase.DatabaseChange.Deletion.Reason.purged, .deleted])
    func deletedZoneClearsSyncedDataAndIgnoresLateAcknowledgements(
        reason: CKDatabase.DatabaseChange.Deletion.Reason
    ) throws {
        let path = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: path.deletingLastPathComponent()) }
        let task = TaskItem(title: "Delete from iCloud")
        let legacy = LocalFocusStore(fileURL: path)
        try legacy.save(FocusStoreSnapshot(tasks: [task], selectedTaskID: task.id, hiddenCalendarIDs: ["local"]))
        let store = SyncFocusStore(fileURL: path)
        let inFlight = store.pending
        #expect(try !store.applyZoneDeletion(reason))
        #expect(try !store.receive(inFlight, acknowledgementsOnly: true))
        let reopened = SyncFocusStore(fileURL: path)
        #expect(reopened.pending.isEmpty)
        #expect(reopened.load() == FocusStoreSnapshot(hiddenCalendarIDs: ["local"]))
    }

    @Test func encryptedZoneResetQueuesExistingDataForRecovery() throws {
        let path = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: path.deletingLastPathComponent()) }
        let task = TaskItem(title: "Recover after encryption reset", createdAt: Date(timeIntervalSince1970: 1_800_000_000))
        try LocalFocusStore(fileURL: path).save(FocusStoreSnapshot(tasks: [task]))
        let store = SyncFocusStore(fileURL: path)
        _ = try store.receive(store.pending)
        #expect(store.pending.isEmpty)
        #expect(try store.applyZoneDeletion(.encryptedDataReset))
        #expect(store.pending.map(\.key.id) == [task.id])
        #expect(store.load()?.tasks == [task])
    }

    @Test func backgroundCatchUpCommitsARecordWithItsTokenAndClearsTokenAfterPurge() throws {
        let path = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: path.deletingLastPathComponent()) }
        let store = SyncFocusStore(fileURL: path)
        let remote = TaskItem(title: "Arrived without push", createdAt: Date(timeIntervalSince1970: 1_800_000_000))
        let replica = SyncReplica(legacy: FocusStoreSnapshot(tasks: [remote]))
        let cursor = CloudCatchUpCursor(database: Data([1]), zone: Data([2]))
        #expect(try store.receive(replica.pending, catchUpCursor: cursor))
        let reopened = SyncFocusStore(fileURL: path)
        #expect(reopened.load()?.tasks == [remote])
        #expect(reopened.catchUpCursor == cursor)
        #expect(try !reopened.applyZoneDeletion(.purged))
        #expect(reopened.catchUpCursor == CloudCatchUpCursor())
        #expect(reopened.load()?.tasks.isEmpty == true)
    }

    private func temporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("focus-store.json")
    }
}

/// A deletion wins against every other version, so it may only leave this device when it is final.
@MainActor
struct DeletionUndoSyncTests {
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_800_000_000))
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")

    private func settledStore(_ engine: (PomodoroEngine) -> Void) throws -> (SyncFocusStore, PomodoroEngine) {
        let store = SyncFocusStore(fileURL: url, clock: clock)
        let phone = PomodoroEngine(clock: clock, store: store)
        engine(phone)
        _ = try store.receive(store.pending, acknowledgementsOnly: true)
        #expect(store.pending.isEmpty)
        return (store, phone)
    }

    @Test func anUndoneDeletionNeverReachesTheOutbox() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let (store, phone) = try settledStore { engine in
            _ = engine.addTask(title: "Report", steps: [TaskStep(title: "Draft", order: 0)])
        }
        let task = phone.tasks[0]
        phone.deleteTask(task.id)
        #expect(store.pending.isEmpty)
        // A record that arrives meanwhile reloads the engine, and the task stays gone.
        let remote = TaskItem(title: "Remote", createdAt: clock.now())
        #expect(try store.receive([SyncEntity(key: RecordKey(.task, remote.id), modifiedAt: 1, payload: .task(remote))]))
        try phone.reloadStoredEntities()
        #expect(phone.tasks.map(\.title) == ["Remote"])
        phone.undoDeletion()
        #expect(phone.tasks.contains(task))
        #expect(store.pending.isEmpty)
    }

    @Test func aFinalDeletionIsSent() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let (store, phone) = try settledStore { _ = $0.addTask(title: "Report") }
        let id = phone.tasks[0].id
        phone.deleteTask(id)
        clock.advance(by: 4)
        phone.tick()
        #expect(store.pending.map(\.key.id) == [id])
        #expect(store.pending.first?.payload == nil)
    }

    @Test func closingTheAppInBetweenSendsTheDeletionAtTheNextLaunch() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let (_, phone) = try settledStore { engine in
            let queue = engine.addQueue(name: "Books", cadence: .daily(targetMinutes: 30), firstItemTitle: "A")
            if let queue { _ = engine.appendQueueItem(to: queue.id, title: "B") }
        }
        let queue = phone.queues[0]
        phone.deleteQueueItem(queue.items[1].id, in: queue.id)
        let store = SyncFocusStore(fileURL: url, clock: clock)
        #expect(store.pending.isEmpty)
        let relaunched = PomodoroEngine(clock: clock, store: store)
        #expect(relaunched.queues[0].items.map(\.title) == ["A"])
        #expect(store.pending.map(\.key.id) == [queue.items[1].id])
    }
}
