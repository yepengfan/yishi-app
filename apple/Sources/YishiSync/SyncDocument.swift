import CloudKit
import Foundation
import YishiCore

/// The local snapshot, the outbox and the sync position, in one file.
struct SyncDocument: FocusStoreDocument, Codable {
    private static let recordTypeVersion = 2

    var snapshot: FocusStoreSnapshot
    var replica: SyncReplica
    var account: String?
    var state: CKSyncEngine.State.Serialization?
    var catchUpCursor: CloudCatchUpCursor?
    var recovery: FocusStorageRecovery?

    private enum CodingKeys: String, CodingKey {
        case cloudReplica, cloudAccount, cloudState, cloudCatchUpCursor, cloudRecordTypeVersion, recovery
    }

    init(snapshot: FocusStoreSnapshot) {
        replica = SyncReplica(legacy: snapshot)
        self.snapshot = replica.project(onto: snapshot)
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let local = try FocusStoreSnapshot(from: decoder)
        if let data = try fields.decodeIfPresent(Data.self, forKey: .cloudReplica) {
            let read = try JSONDecoder.read(SyncReplica.self, from: data)
            guard read.isComplete else { throw CocoaError(.coderReadCorrupt) }
            replica = read.value
        } else {
            replica = SyncReplica(legacy: local)
        }
        snapshot = replica.project(onto: local)
        account = try fields.decodeIfPresent(String.self, forKey: .cloudAccount)
        recovery = try fields.decodeIfPresent(FocusStorageRecovery.self, forKey: .recovery)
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
        try fields.encodeIfPresent(recovery, forKey: .recovery)
    }

    init(decoding data: Data) throws {
        let read = try JSONDecoder.read(Self.self, from: data, dates: .iso8601)
        guard read.isComplete else { throw CocoaError(.coderReadCorrupt) }
        self = read.value
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    // MARK: - Recovery

    /// The file holds each record twice, in the snapshot and in the sync part, so one can fill gaps in the other.
    init(salvaging data: Data, at date: Date) {
        let file = DamagedJSON(data, keys: FocusStoreSnapshot.fileKeys)
        let local = FocusStoreSnapshot.salvage(file)
        let sync = file.base64("cloudReplica").map(SyncReplica.salvage)
        var replica = sync?.content ?? SyncReplica(legacy: FocusStoreSnapshot())
        let unreadEntries = replica.add(sync?.unread ?? [], filling: local.content, trustingLocal: true)
        let covered = Set(replica.entities.keys).union(unreadEntries.compactMap(SyncReplica.key))
        self.replica = replica
        account = file.value(String.self, "cloudAccount")
        snapshot = replica.project(onto: local.content)
        recovery = FocusStorageRecovery(
            date: date, damagedPlaces: local.damaged + (sync?.damaged ?? 1),
            unread: unreadEntries + local.unread.filter { record in
                !(record.syncKey.map(covered.contains) ?? false)
            }
        )
        startSyncOver()
    }

    mutating func restoreUnreadRecords() -> Int {
        guard let kept = recovery?.unread, !kept.isEmpty else { return 0 }
        var local = snapshot
        let result = local.restore(kept.filter { $0.list != .syncEntries })
        let entries = kept.filter { $0.list == .syncEntries }
        let unreadEntries = replica.add(entries, filling: local)
        let restored = result.restored + entries.count - unreadEntries.count
        guard restored > 0 else { return 0 }
        snapshot = replica.project(onto: snapshot)
        recovery?.unread = unreadEntries + result.unread
        startSyncOver()
        return restored
    }

    /// Fetches every record again, and offers every local record for a comparison with the server.
    private mutating func startSyncOver() {
        state = nil
        catchUpCursor = nil
        replica.requeueAll()
    }
}

private extension UnreadRecord {
    var syncKey: RecordKey? {
        let kind: RecordKind? = switch list {
        case .tasks: .task
        case .steps: .taskStep
        case .queues: .queue
        case .items: .queueItem
        case .sessions: .focusSession
        case .syncEntries: nil
        }
        return kind.flatMap { kind in recordID.map { RecordKey(kind, $0) } }
    }
}
