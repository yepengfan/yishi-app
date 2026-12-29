import Foundation
import YishiCore

extension SyncReplica {
    /// The part of an entry that says how it relates to other versions of the record.
    private struct Header: Decodable {
        let key: RecordKey
        let modifiedAt: Double
        let revision: UUID
    }

    static func key(of entry: UnreadRecord) -> RecordKey? {
        entry.list == .syncEntries ? (try? JSONDecoder().decode(Header.self, from: entry.json))?.key : nil
    }

    /// Reads every entry of a damaged sync part that can still be read.
    static func salvage(_ data: Data) -> Salvaged<SyncReplica> {
        let file = DamagedJSON(data, keys: ["entities", "unsent"])
        // The list alternates keys and entries. An entry names its key, so the keys are not needed.
        let found = file.objects("entities", fields: ["key", "revision"])
        let entries = found.objects.filter { fields(of: $0.json).contains("revision") }
        var replica = SyncReplica(legacy: FocusStoreSnapshot())
        let unread = replica.add(entries.map { UnreadRecord(.syncEntries, position: $0.position, json: $0.json) })
        return Salvaged(replica, unread: unread, damaged: found.damaged)
    }

    /// Adds the entries this version can read, then the records of `local` that have no entry.
    /// Returns the entries that it cannot read.
    ///
    /// `trustingLocal` is for a damaged file. Its two parts were written together, so a record that is present
    /// in `local` was not deleted, whatever its entry says.
    mutating func add(
        _ entries: [UnreadRecord], filling local: FocusStoreSnapshot? = nil, trustingLocal: Bool = false
    ) -> [UnreadRecord] {
        var unread: [UnreadRecord] = []
        var headers: [RecordKey: Header] = [:]
        for entry in entries {
            if let read = try? JSONDecoder.read(SyncEntity.self, from: entry.json), read.value.isConsistent,
               read.value.payload != nil || Self.fields(of: entry.json).isSubset(of: Self.deletionFields) {
                let entity = read.value
                // An equal version replaces the one here, which can lack a value that was unknown before.
                if entities[entity.key]?.supersedes(entity) != true { entities[entity.key] = entity }
                if !read.isComplete { unread.append(entry) }
            } else {
                unread.append(entry)
                if let header = try? JSONDecoder().decode(Header.self, from: entry.json) { headers[header.key] = header }
            }
        }
        guard let local else { return unread }
        let filled = fill(from: local, headers: headers, trustingLocal: trustingLocal)
        // The other part of the file had these records in a readable form.
        return unread.filter { Self.key(of: $0).map(filled.contains) != true }
    }

    /// A record without an entry gets the oldest possible time, so any version on the server wins over it.
    private mutating func fill(
        from local: FocusStoreSnapshot, headers: [RecordKey: Header], trustingLocal: Bool
    ) -> Set<RecordKey> {
        let history = Self.sessionSeconds(local.sessions)
        let baselines = local.queues.flatMap(\.items).reduce(into: [UUID: Double]()) { values, item in
            values[item.id] = max(0, item.spentSeconds - history[item.id, default: 0])
        }
        var filled: Set<RecordKey> = []
        for (key, payload) in Self.flatten(local, baselines: baselines) {
            guard entities[key] == nil || trustingLocal && entities[key]?.payload == nil else { continue }
            entities[key] = SyncEntity(
                key: key, modifiedAt: headers[key]?.modifiedAt ?? Date.distantPast.timeIntervalSince1970,
                revision: headers[key]?.revision ?? UUID(), payload: payload
            )
            filled.insert(key)
        }
        return filled
    }

    /// Everything a deletion holds. An entry with other fields lost its payload to damage and deletes nothing.
    private static let deletionFields: Set<String> = ["key", "modifiedAt", "revision", "isRecurrenceUndo"]

    private static func fields(of json: Data) -> Set<String> {
        Set((try? JSONSerialization.jsonObject(with: json) as? [String: Any])?.keys.map { $0 } ?? [])
    }
}

private extension SyncEntity {
    var isConsistent: Bool {
        guard let payload else { return true }
        let kind: RecordKind = switch payload {
        case .task: .task
        case .taskStep: .taskStep
        case .queue: .queue
        case .queueItem: .queueItem
        case .focusSession: .focusSession
        }
        return kind == key.kind && payload.id == key.id
    }
}
