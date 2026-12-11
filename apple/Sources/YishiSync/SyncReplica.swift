import Foundation
import YishiCore

package enum RecordKind: String, Codable, Sendable {
    case task = "Task"
    case queue = "Queue"
    case queueItem = "QueueItem"
    case focusSession = "FocusSession"
}

package struct RecordKey: Hashable, Codable, Sendable {
    package let kind: RecordKind
    let id: UUID

    var name: String { "\(kind.rawValue):\(id.uuidString)" }

    init(_ kind: RecordKind, _ id: UUID) {
        self.kind = kind
        self.id = id
    }

    init?(name: String) {
        let parts = name.split(separator: ":")
        guard parts.count == 2, let kind = RecordKind(rawValue: String(parts[0])),
              let id = UUID(uuidString: String(parts[1])) else { return nil }
        self.init(kind, id)
    }
}

package struct SyncEntity: Codable, Equatable, Sendable {
    package let key: RecordKey
    let modifiedAt: Double
    let revision: UUID
    let payload: SyncPayload?

    init(key: RecordKey, modifiedAt: Double, revision: UUID = UUID(), payload: SyncPayload?) {
        self.key = key
        self.modifiedAt = modifiedAt
        self.revision = revision
        self.payload = payload
    }

    func supersedes(_ other: Self) -> Bool {
        if (payload == nil) != (other.payload == nil) { return payload == nil }
        if modifiedAt != other.modifiedAt { return modifiedAt > other.modifiedAt }
        return revision.uuidString > other.revision.uuidString
    }
}

package struct SyncReplica: Codable, Sendable {
    private var entities: [RecordKey: SyncEntity] = [:]
    private var unsent: Set<RecordKey> = []

    package init(legacy: FocusStoreSnapshot) {
        let history = Self.sessionSeconds(legacy.sessions)
        let baselines = legacy.queues.flatMap(\.items).reduce(into: [UUID: Double]()) { values, item in
            values[item.id] = max(0, item.spentSeconds - history[item.id, default: 0])
        }
        for (key, payload) in Self.flatten(legacy, baselines: baselines) {
            entities[key] = SyncEntity(key: key, modifiedAt: payload.legacyDate.timeIntervalSince1970, payload: payload)
            unsent.insert(key)
        }
    }

    package var pending: [SyncEntity] {
        unsent.compactMap { entities[$0] }.sorted { $0.key.name < $1.key.name }
    }

    package mutating func capture(old: FocusStoreSnapshot, new: FocusStoreSnapshot, now: Date) {
        let baselines = entities.values.reduce(into: [UUID: Double]()) { values, entity in
            if case .queueItem(let entry) = entity.payload { values[entity.key.id] = entry.carriedOverSeconds }
        }
        let before = Self.flatten(old, baselines: baselines)
        let after = Self.flatten(new, baselines: baselines)
        for key in Set(before.keys).union(after.keys) where before[key] != after[key] {
            guard entities[key].map({ $0.payload != nil }) ?? true else { continue }
            let previous = entities[key]?.modifiedAt.nextUp ?? -.infinity
            let timestamp = max(now.timeIntervalSince1970, previous)
            entities[key] = SyncEntity(key: key, modifiedAt: timestamp, payload: after[key])
            unsent.insert(key)
        }
    }

    package mutating func receive(_ incoming: SyncEntity) {
        if let current = entities[incoming.key], current.supersedes(incoming) {
            unsent.insert(current.key)
        } else {
            entities[incoming.key] = incoming
            unsent.remove(incoming.key)
        }
    }

    mutating func acknowledge(_ saved: SyncEntity) {
        // An in-flight response can arrive after the zone has been purged locally.
        guard entities[saved.key] != nil else { return }
        receive(saved)
    }

    mutating func receiveDeletion(_ key: RecordKey) {
        entities[key] = SyncEntity(key: key, modifiedAt: entities[key]?.modifiedAt ?? 0, payload: nil)
        unsent.remove(key)
    }

    mutating func requeueAll() {
        unsent.formUnion(entities.keys)
    }

    package func project(onto local: FocusStoreSnapshot) -> FocusStoreSnapshot {
        let payloads = entities.values.compactMap(\.payload)
        var snapshot = local
        snapshot.tasks = payloads.compactMap { if case .task(let value) = $0 { value } else { nil } }
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        snapshot.sessions = payloads.compactMap { if case .focusSession(let value) = $0 { value } else { nil } }
            .sorted { ($0.endedAt, $0.id.uuidString) < ($1.endedAt, $1.id.uuidString) }
        let history = Self.sessionSeconds(snapshot.sessions)
        let entries = payloads.compactMap { if case .queueItem(let value) = $0 { value } else { nil } }
        let entriesByQueue = Dictionary(grouping: entries, by: \.queueID)
        let headers = payloads.compactMap { if case .queue(let value) = $0 { value } else { nil } }
        snapshot.queues = headers
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
            .map { header in
                let items = entriesByQueue[header.id, default: []]
                    .sorted { ($0.position, $0.id.uuidString) < ($1.position, $1.id.uuidString) }
                    .map { $0.item(sessionSeconds: history[$0.id, default: 0]) }
                return header.queue(items: items)
            }
        return snapshot
    }

    private static func flatten(
        _ snapshot: FocusStoreSnapshot, baselines: [UUID: Double]
    ) -> [RecordKey: SyncPayload] {
        var result: [RecordKey: SyncPayload] = [:]
        for task in snapshot.tasks { result[RecordKey(.task, task.id)] = .task(task) }
        for session in snapshot.sessions { result[RecordKey(.focusSession, session.id)] = .focusSession(session) }
        for queue in snapshot.queues {
            result[RecordKey(.queue, queue.id)] = .queue(QueueHeader(queue))
            for (position, item) in queue.items.enumerated() {
                result[RecordKey(.queueItem, item.id)] = .queueItem(QueueEntry(
                    item, queueID: queue.id, position: position, carriedOverSeconds: baselines[item.id, default: 0]
                ))
            }
        }
        return result
    }

    private static func sessionSeconds(_ sessions: [FocusSession]) -> [UUID: Double] {
        var seen: Set<UUID> = []
        return sessions.reduce(into: [:]) { totals, session in
            if let itemID = session.queueItemID, seen.insert(session.id).inserted {
                totals[itemID, default: 0] += session.actualSeconds
            }
        }
    }
}
