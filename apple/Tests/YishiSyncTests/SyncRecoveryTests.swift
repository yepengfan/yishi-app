import CloudKit
import Foundation
import Testing
import YishiCore
@testable import YishiSync

/// A damaged file with iCloud on: nothing is deleted elsewhere, and the server fills the gaps.
@MainActor
@Suite("Damaged data file with sync")
final class SyncRecoveryTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_800_000_000))
    private var url: URL { folder.appendingPathComponent("focus-store.json") }
    private let fixture: Data

    init() throws {
        fixture = try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Fixtures/store-0.1.22-sync.json"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try? FileManager.default.removeItem(at: folder)
    }

    private func open(_ data: Data? = nil) throws -> SyncFocusStore {
        if let data { try data.write(to: url) }
        return SyncFocusStore(fileURL: url, clock: clock)
    }

    private func fields(_ data: Data) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func replicaText(_ data: Data) throws -> String {
        let text = try #require(try fields(data)["cloudReplica"] as? String)
        return try #require(Data(base64Encoded: text).flatMap { String(bytes: $0, encoding: .utf8) })
    }

    private func replacing(replica: String, in data: Data) throws -> Data {
        var fields = try fields(data)
        fields["cloudReplica"] = Data(replica.utf8).base64EncodedString()
        return try JSONSerialization.data(withJSONObject: fields)
    }

    private var copies: [String] {
        get throws { try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.contains(".damaged-") } }
    }

    private func titles(_ store: SyncFocusStore) -> Set<String> { Set(store.load()?.tasks.map(\.title) ?? []) }
    private func deletions(_ store: SyncFocusStore) -> Set<RecordKey> {
        Set(store.pending.filter { $0.payload == nil }.map(\.key))
    }

    @Test func aFileFromVersion0122OpensUnchanged() throws {
        let store = try open(fixture)
        #expect(store.status == FocusStorageStatus())
        #expect(titles(store) == ["Quarterly report / draft", "Water the plants"])
        #expect(store.load()?.queues.first?.items.count == 2)
        #expect(store.load()?.sessions.count == 2)
        #expect(PomodoroEngine(clock: clock, store: InMemoryFocusStore(initialSnapshot: store.load())).activeSession != nil)
        #expect(deletions(store).count == 1)
        #expect(store.catchUpCursor == CloudCatchUpCursor(database: Data([1]), zone: Data([2])))
        #expect(try !store.bind(to: "another account"))
        #expect(try Data(contentsOf: url) == fixture)
    }

    /// Damage at any place never turns into a deletion, and the original bytes stay.
    @Test(arguments: ["cut", "zeros", "text"]) func damageAnywhereDeletesNothing(kind: String) throws {
        let deleted = try deletions(open(fixture))
        for offset in stride(from: 1, to: fixture.count, by: 97) {
            var data = fixture
            switch kind {
            case "cut": data = data.prefix(offset)
            case "zeros": data.replaceSubrange(offset..<min(offset + 40, data.count), with: Data(count: 40))
            default: data.replaceSubrange(offset..<min(offset + 3, data.count), with: Data("\"}]".utf8))
            }
            for name in try copies { try FileManager.default.removeItem(at: folder.appendingPathComponent(name)) }
            let store = try open(data)
            #expect(deletions(store).isSubset(of: deleted), "A deletion appeared at \(offset)")
            guard store.status.recovery != nil else { continue }
            #expect(store.state == nil)
            #expect(store.catchUpCursor == CloudCatchUpCursor())
            #expect(try copies.count == 1)
            if kind != "cut" { #expect(titles(store).count == 2, "A task is gone at \(offset)") }
            // What was read is written in a form that opens without a second recovery.
            let again = try open()
            #expect(!again.status.recoveredThisLaunch)
            #expect(again.load() == store.load())
            #expect(again.pending == store.pending)
        }
    }

    @Test func withoutTheSyncPartTheServerWinsAndOnlyMissingRecordsAreUploaded() throws {
        let store = try open(replacing(replica: "{", in: fixture))
        let local = try #require(store.load())
        #expect(titles(store) == ["Quarterly report / draft", "Water the plants"])
        #expect(store.status.recovery?.damagedPlaces == 1)
        #expect(deletions(store).isEmpty)

        var older = try #require(local.tasks.first { $0.title == "Quarterly report / draft" })
        older.title = "Name on the server"
        let deleted = try #require(local.tasks.first { $0.title == "Water the plants" })
        let long = Date(timeIntervalSince1970: 1_000).timeIntervalSince1970
        older.steps = []
        _ = try store.receive([
            SyncEntity(key: RecordKey(.task, older.id), modifiedAt: long, payload: .task(older)),
            SyncEntity(key: RecordKey(.task, deleted.id), modifiedAt: long, payload: nil)
        ], acknowledgementsOnly: true)
        #expect(titles(store) == ["Name on the server"])
        #expect(!store.pending.contains { $0.key.kind == .task })
        #expect(store.pending.contains { $0.key.kind == .queue })
        #expect(store.pending.contains { $0.key.kind == .focusSession })
    }

    @Test func oneBrokenEntryLeavesUnsentEditsAndDeletions() throws {
        let first = try open(fixture)
        let deleted = deletions(first)
        let engine = PomodoroEngine(clock: clock, store: first)
        let added = try #require(engine.addTask(title: "Written offline"))
        let edit = try #require(first.pending.first { $0.key.id == added.id })

        let data = try Data(contentsOf: url)
        let replica = try replicaText(data)
        let store = try open(replacing(replica: replica.replacingOccurrences(of: "\"Chapter 1\"", with: "\"Chapter 1"), in: data))
        #expect(store.status.recovery != nil)
        #expect(store.pending.contains(edit))
        #expect(deletions(store) == deleted)
        // The other part of the file still had the item.
        #expect(store.load()?.queues.first?.items.map(\.title) == ["Chapter 1", "Chapter 2"])
    }

    @Test func aRecordMissingHereComesFromTheServer() throws {
        let before = try open(fixture)
        let report = try #require(before.load()?.tasks.first { $0.title == "Quarterly report / draft" })
        // Both parts lose the task.
        var text = try #require(String(bytes: fixture, encoding: .utf8))
        text = text.replacingOccurrences(of: "\"Quarterly report", with: "\u{1}Quarterly report")
        let replica = try replicaText(fixture).replacingOccurrences(of: "\"Quarterly report", with: "\u{1}Quarterly report")
        text = text.replacingOccurrences(
            of: try #require(try fields(fixture)["cloudReplica"] as? String), with: Data(replica.utf8).base64EncodedString()
        )
        let store = try open(Data(text.utf8))
        #expect(titles(store) == ["Water the plants"])
        #expect(!deletions(store).contains(RecordKey(.task, report.id)))
        var header = report
        header.steps = []
        #expect(try store.receive([SyncEntity(key: RecordKey(.task, report.id), modifiedAt: 1, payload: .task(header))]))
        #expect(titles(store) == ["Quarterly report / draft", "Water the plants"])
    }

    @Test func anUnknownColorNeverDeletesTheQueueElsewhere() throws {
        var fields = try fields(fixture)
        var queues = try #require(fields["queues"] as? [[String: Any]])
        let accent = try #require(queues[0]["accent"] as? String)
        queues[0]["accent"] = "violet"
        fields["queues"] = queues
        let replica = try replicaText(fixture).replacingOccurrences(of: "\"\(accent)\"", with: "\"violet\"")
        let data = try replacing(replica: replica, in: JSONSerialization.data(withJSONObject: fields))
        let deleted = try deletions(open(fixture))

        let store = try open(data)
        #expect(store.load()?.queues.isEmpty == true)
        #expect(deletions(store) == deleted)
        #expect(store.status.recovery?.unreadCount == 1)
        let engine = PomodoroEngine(clock: clock, store: store)
        _ = engine.addTask(title: "Later")
        #expect(deletions(store) == deleted)

        // The next version knows the color: the kept record comes back with its items.
        let kept = try Data(contentsOf: url)
        var saved = try self.fields(kept)
        var recovery = try #require(saved["recovery"] as? [String: Any])
        var unread = try #require(recovery["unread"] as? [[String: Any]])
        let json = try #require((unread[0]["json"] as? String).flatMap { Data(base64Encoded: $0) })
        let known = try #require(String(bytes: json, encoding: .utf8)).replacingOccurrences(of: "violet", with: accent)
        unread[0]["json"] = Data(known.utf8).base64EncodedString()
        recovery["unread"] = unread
        saved["recovery"] = recovery
        let updated = try open(JSONSerialization.data(withJSONObject: saved))
        #expect(updated.load()?.queues.first?.items.count == 2)
        #expect(updated.status.recovery?.unreadCount == 0)
    }

    @Test func aLostAccountNameBindsToTheActiveAccount() throws {
        var fields = try fields(fixture)
        fields["cloudAccount"] = 7
        let store = try open(JSONSerialization.data(withJSONObject: fields))
        #expect(try store.bind(to: "active"))
        #expect(try !store.bind(to: "another"))
        #expect(titles(store).count == 2)
    }

    @Test func deletingTheICloudDataAlsoDeletesTheCopiesAndTheRecordsSetAside() throws {
        let replica = try replicaText(fixture)
        let store = try open(replacing(replica: String(replica.dropLast(300)), in: fixture))
        #expect(try copies.count == 1)
        _ = try store.applyZoneDeletion(.purged)
        #expect(try copies.isEmpty)
        #expect(store.status.recovery == nil)
        #expect(try fields(Data(contentsOf: url))["recovery"] == nil)
    }

    @Test func aKeyResetKeepsTheCopies() throws {
        let store = try open(replacing(replica: "{", in: fixture))
        #expect(try store.applyZoneDeletion(.encryptedDataReset))
        #expect(try copies.count == 1)
    }

    /// Review test b4: a save fails, then a fetched record reloads the engine.
    @Test func aFetchedRecordDoesNotReplaceAChangeThatCouldNotBeSaved() throws {
        let store = try open(fixture)
        let engine = PomodoroEngine(clock: clock, store: store)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        _ = engine.addTask(title: "Unsaved")
        #expect(engine.storageStatus.saveFailure != nil)
        let remote = TaskItem(title: "Remote", createdAt: clock.now())
        let entity = SyncEntity(key: RecordKey(.task, remote.id), modifiedAt: 1, payload: .task(remote))
        #expect(throws: (any Error).self) { try store.receive([entity]) }
        try engine.reloadStoredEntities()
        #expect(engine.tasks.contains { $0.title == "Unsaved" })
        #expect(engine.storageStatus.saveFailure != nil)

        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        #expect(try store.receive([entity]))
        try engine.reloadStoredEntities()
        #expect(engine.storageStatus.saveFailure == nil)
        #expect(try titles(open()).isSuperset(of: ["Unsaved", "Remote"]))
    }

    /// Counts how often sync is told that there are records to send.
    private final class NoticeCounter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        var count: Int { lock.withLock { value } }
        func add() { lock.withLock { value += 1 } }
    }

    /// A store with a change that could not be written, on a disk that takes writes again.
    private func storeAfterAFailedSave(_ notices: NoticeCounter) throws -> (SyncFocusStore, PomodoroEngine) {
        let store = try open(fixture)
        store.observeLocalChanges { notices.add() }
        let engine = PomodoroEngine(clock: clock, store: store)
        let before = notices.count
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        _ = engine.addTask(title: "Unsaved")
        #expect(engine.storageStatus.saveFailure != nil)
        #expect(notices.count == before, "Nothing may be sent before it is in the file")
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        return (store, engine)
    }

    @Test func aSaveThatSucceedsOnTheSecondAttemptIsSent() throws {
        let notices = NoticeCounter()
        let (store, engine) = try storeAfterAFailedSave(notices)
        let before = notices.count
        engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        #expect(engine.storageStatus.saveFailure == nil)
        #expect(store.pending.contains { $0.key.kind == .task })
        #expect(notices.count == before + 1)
        try store.save(#require(store.load()))
        #expect(notices.count == before + 1, "One change is told once")
    }

    /// Sync writes its own position to the same file, and that write can be the first one to succeed.
    @Test func aChangeThatSyncWritesAlongIsSent() throws {
        let notices = NoticeCounter()
        let (store, engine) = try storeAfterAFailedSave(notices)
        let before = notices.count
        _ = try store.receive([], catchUpCursor: CloudCatchUpCursor(database: Data([9])))
        #expect(store.status.saveFailure == nil)
        engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        #expect(notices.count == before + 1)
    }
}
