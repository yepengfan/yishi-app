import CloudKit
import Foundation
import YishiCore

/// The local snapshot and outbox share one atomic write. The top-level snapshot remains
/// readable by LocalFocusStore so existing installations can be upgraded in place.
final class SyncFocusStore: FocusStoreProtocol, @unchecked Sendable {
    private let fileURL: URL
    private let clock: any FocusClock
    private let lock = NSLock()
    private var document: Document
    private var didWriteChanges: (@Sendable () -> Void)?

    init(fileURL: URL, legacy: LocalFocusStore? = nil, clock: any FocusClock = SystemFocusClock()) throws {
        self.fileURL = fileURL
        self.clock = clock
        if FileManager.default.fileExists(atPath: fileURL.path) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            document = try decoder.decode(Document.self, from: Data(contentsOf: fileURL))
        } else {
            document = Document(snapshot: try legacy?.load() ?? FocusStoreSnapshot())
        }
    }

    func observeLocalChanges(_ callback: @escaping @Sendable () -> Void) {
        lock.withLock { didWriteChanges = callback }
    }

    func load() -> FocusStoreSnapshot? {
        lock.withLock { document.snapshot }
    }

    func save(_ snapshot: FocusStoreSnapshot) throws {
        let callback = try lock.withLock {
            var next = document
            next.replica.capture(old: next.snapshot, new: snapshot, now: clock.now())
            next.snapshot = snapshot
            let changed = next.replica.pending != document.replica.pending
            try commit(next)
            return changed ? didWriteChanges : nil
        }
        callback?()
    }

    func reset() throws {
        try save(FocusStoreSnapshot())
    }

    var pending: [SyncEntity] { lock.withLock { document.replica.pending } }

    func bind(to account: String) throws -> Bool {
        try lock.withLock {
            if let bound = document.account { return bound == account }
            var next = document
            next.account = account
            try commit(next)
            return true
        }
    }

    var state: CKSyncEngine.State.Serialization? { lock.withLock { document.state } }
    var catchUpCursor: CloudCatchUpCursor { lock.withLock { document.catchUpCursor ?? CloudCatchUpCursor() } }

    func saveState(_ state: CKSyncEngine.State.Serialization) throws {
        try lock.withLock {
            var next = document
            next.state = state
            try commit(next)
        }
    }

    /// Returns true when the live domain model needs reloading.
    func receive(
        _ entities: [SyncEntity], deletions: [RecordKey] = [], acknowledgementsOnly: Bool = false,
        catchUpCursor: CloudCatchUpCursor? = nil
    ) throws -> Bool {
        return try lock.withLock {
            if entities.isEmpty && deletions.isEmpty
                && (catchUpCursor == nil || catchUpCursor == document.catchUpCursor) { return false }
            var next = document
            for entity in entities {
                if acknowledgementsOnly {
                    next.replica.acknowledge(entity)
                } else {
                    next.replica.receive(entity)
                }
            }
            for deletion in deletions { next.replica.receiveDeletion(deletion) }
            next.snapshot = next.replica.project(onto: document.snapshot)
            if let catchUpCursor { next.catchUpCursor = catchUpCursor }
            let changed = next.snapshot != document.snapshot
            try commit(next)
            return changed
        }
    }

    /// Returns whether CloudKit needs a replacement zone populated from the local data.
    func applyZoneDeletion(_ reason: CKDatabase.DatabaseChange.Deletion.Reason) throws -> Bool {
        try lock.withLock {
            var next = document
            let recover = reason == .encryptedDataReset
            if recover {
                next.replica.requeueAll()
                next.catchUpCursor = nil
            } else {
                next = Document(
                    snapshot: FocusStoreSnapshot(
                        selectedPresetMinutes: document.snapshot.selectedPresetMinutes,
                        hiddenCalendarIDs: document.snapshot.hiddenCalendarIDs
                    )
                )
                next.account = document.account
                next.state = document.state
            }
            try commit(next)
            return recover
        }
    }

    private func commit(_ next: Document) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(next)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
        document = next
    }

    private struct Document: Codable {
        private static let recordTypeVersion = 2

        var snapshot: FocusStoreSnapshot
        var replica: SyncReplica
        var account: String?
        var state: CKSyncEngine.State.Serialization?
        var catchUpCursor: CloudCatchUpCursor?

        private enum CodingKeys: String, CodingKey {
            case cloudReplica, cloudAccount, cloudState, cloudCatchUpCursor, cloudRecordTypeVersion
        }

        init(snapshot: FocusStoreSnapshot) {
            replica = SyncReplica(legacy: snapshot)
            self.snapshot = replica.project(onto: snapshot)
        }

        init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            let local = try FocusStoreSnapshot(from: decoder)
            if let data = try fields.decodeIfPresent(Data.self, forKey: .cloudReplica) {
                replica = try JSONDecoder().decode(SyncReplica.self, from: data)
            } else {
                replica = SyncReplica(legacy: local)
            }
            snapshot = replica.project(onto: local)
            account = try fields.decodeIfPresent(String.self, forKey: .cloudAccount)
            let receivedVersion = try fields.decodeIfPresent(Int.self, forKey: .cloudRecordTypeVersion) ?? 0
            // Older clients can advance past TaskStep records they don't recognize: version 1 added
            // TaskStep, and version 2 added queue item steps, which earlier clients cannot decode.
            if receivedVersion >= Self.recordTypeVersion {
                state = try fields.decodeIfPresent(CKSyncEngine.State.Serialization.self, forKey: .cloudState)
                catchUpCursor = try fields.decodeIfPresent(CloudCatchUpCursor.self, forKey: .cloudCatchUpCursor)
            }
        }

        func encode(to encoder: any Encoder) throws {
            try snapshot.encode(to: encoder)
            var fields = encoder.container(keyedBy: CodingKeys.self)
            try fields.encode(JSONEncoder().encode(replica), forKey: .cloudReplica)
            try fields.encodeIfPresent(account, forKey: .cloudAccount)
            try fields.encodeIfPresent(state, forKey: .cloudState)
            try fields.encodeIfPresent(catchUpCursor, forKey: .cloudCatchUpCursor)
            try fields.encode(Self.recordTypeVersion, forKey: .cloudRecordTypeVersion)
        }
    }
}
