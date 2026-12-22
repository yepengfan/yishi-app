import Foundation
import YishiCore

package enum RecordKind: String, Codable, Sendable {
    case task = "Task"
    case taskStep = "TaskStep"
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
    let isRecurrenceUndo: Bool?

    init(
        key: RecordKey, modifiedAt: Double, revision: UUID = UUID(), payload: SyncPayload?,
        isRecurrenceUndo: Bool? = nil
    ) {
        self.key = key
        self.modifiedAt = modifiedAt
        self.revision = revision
        self.payload = payload
        self.isRecurrenceUndo = isRecurrenceUndo
    }

    func supersedes(_ other: Self) -> Bool {
        let isDeletion = payload == nil && isRecurrenceUndo != true
        let otherIsDeletion = other.payload == nil && other.isRecurrenceUndo != true
        if isDeletion != otherIsDeletion { return isDeletion }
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
        let restored = Set(new.tasks.filter { !$0.isCompleted && $0.recurrence != nil }.map(\.id))
        let undoneSuccessors = Set(old.tasks.compactMap { task -> UUID? in
            guard let predecessor = task.recurrencePredecessorID, restored.contains(predecessor),
                  after[RecordKey(.task, task.id)] == nil else { return nil }
            return task.id
        })
        let revision = UUID()
        for key in Set(before.keys).union(after.keys) where before[key] != after[key] {
            if let current = entities[key], current.payload == nil, current.isRecurrenceUndo != true { continue }
            let previous = entities[key]?.modifiedAt.nextUp ?? -.infinity
            let timestamp = max(now.timeIntervalSince1970, previous)
            let isUndo = after[key] == nil && Self.belongsToUndoneOccurrence(before[key], ids: undoneSuccessors)
            entities[key] = SyncEntity(
                key: key, modifiedAt: timestamp, revision: revision, payload: after[key],
                isRecurrenceUndo: isUndo ? true : nil
            )
            unsent.insert(key)
        }
        discardDetachedSteps()
    }

    private static func belongsToUndoneOccurrence(_ payload: SyncPayload?, ids: Set<UUID>) -> Bool {
        switch payload {
        case .task(let task): ids.contains(task.id)
        case .taskStep(let entry): entry.taskID.map(ids.contains) == true
        default: false
        }
    }

    package mutating func receive(_ incoming: SyncEntity) {
        if let current = entities[incoming.key], current.supersedes(incoming) {
            unsent.insert(current.key)
        } else {
            entities[incoming.key] = incoming
            unsent.remove(incoming.key)
            discardDetachedSteps()
        }
    }

    /// Tombstones every step whose task, queue item, or parent step was deleted, including steps added
    /// concurrently on another device, so a conflict never leaves an orphaned step behind.
    private mutating func discardDetachedSteps() {
        func isDeleted(_ key: RecordKey) -> Bool {
            guard let entity = entities[key] else { return false }
            if case .queueItem(let item) = entity.payload { return isDeleted(RecordKey(.queue, item.queueID)) }
            return entity.payload == nil && entity.isRecurrenceUndo != true
        }
        var changed = true
        while changed {
            changed = false
            for entity in entities.values {
                guard case .taskStep(let entry) = entity.payload else { continue }
                let ownerDeleted = entry.owner.map { isDeleted($0.key) } ?? true
                let parentDeleted = entry.parentStepID.map { isDeleted(RecordKey(.taskStep, $0)) } ?? false
                if ownerDeleted || parentDeleted {
                    tombstoneStep(entity)
                    changed = true
                }
            }
        }
    }

    private mutating func tombstoneStep(_ entity: SyncEntity) {
        entities[entity.key] = SyncEntity(key: entity.key, modifiedAt: entity.modifiedAt.nextUp, payload: nil)
        unsent.insert(entity.key)
    }

    mutating func acknowledge(_ saved: SyncEntity) {
        // An in-flight response can arrive after the zone has been purged locally.
        guard entities[saved.key] != nil else { return }
        receive(saved)
    }

    mutating func receiveDeletion(_ key: RecordKey) {
        let tombstone = SyncEntity(key: key, modifiedAt: entities[key]?.modifiedAt ?? 0, payload: nil)
        entities[key] = tombstone
        unsent.remove(key)
        discardDetachedSteps()
    }

    mutating func requeueAll() {
        unsent.formUnion(entities.keys)
    }

    package func project(onto local: FocusStoreSnapshot) -> FocusStoreSnapshot {
        let payloads = entities.values.compactMap(\.payload)
        var snapshot = local
        snapshot.tasks = Self.projectTasks(payloads)
        snapshot.sessions = payloads.compactMap { if case .focusSession(let value) = $0 { value } else { nil } }
            .sorted { ($0.endedAt, $0.id.uuidString) < ($1.endedAt, $1.id.uuidString) }
        let history = Self.sessionSeconds(snapshot.sessions)
        let stepsByOwner = Self.stepsByOwner(payloads)
        snapshot.tasks = snapshot.tasks.map { task in
            var task = task
            task.steps = stepsByOwner[.task(task.id), default: []].attachedSteps()
            return task
        }
        let entries = payloads.compactMap { if case .queueItem(let value) = $0 { value } else { nil } }
        let entriesByQueue = Dictionary(grouping: entries, by: \.queueID)
        let headers = payloads.compactMap { if case .queue(let value) = $0 { value } else { nil } }
        snapshot.queues = headers
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
            .map { header in
                let items = entriesByQueue[header.id, default: []]
                    .sorted { ($0.position, $0.id.uuidString) < ($1.position, $1.id.uuidString) }
                    .map { entry in
                        var item = entry.item(sessionSeconds: history[entry.id, default: 0])
                        item.steps = stepsByOwner[.queueItem(entry.id), default: []].attachedSteps()
                        return item
                    }
                return header.queue(items: items)
            }
        return snapshot
    }

    private static func stepsByOwner(_ payloads: [SyncPayload]) -> [StepOwner: [TaskStep]] {
        payloads.reduce(into: [:]) { result, payload in
            if case .taskStep(let entry) = payload, let owner = entry.owner {
                result[owner, default: []].append(entry.step)
            }
        }
    }

    private static func projectTasks(_ payloads: [SyncPayload]) -> [TaskItem] {
        let tasks = payloads.compactMap { if case .task(let value) = $0 { value } else { nil } }
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        let openSeries = Dictionary(uniqueKeysWithValues: tasks.compactMap { task -> (UUID, UUID)? in
            guard !task.isCompleted, let series = task.recurrenceSeriesID else { return nil }
            return (task.id, series)
        })
        var visibleSeries: Set<UUID> = []
        return tasks.filter { task in
            guard let series = openSeries[task.id] else { return true }
            // A successor may arrive before its predecessor's completion, or outlive its undo.
            if let predecessor = task.recurrencePredecessorID, openSeries[predecessor] == series { return false }
            return visibleSeries.insert(series).inserted
        }
    }

    private static func flatten(
        _ snapshot: FocusStoreSnapshot, baselines: [UUID: Double]
    ) -> [RecordKey: SyncPayload] {
        var result: [RecordKey: SyncPayload] = [:]
        for task in snapshot.tasks {
            var header = task
            header.steps = []
            result[RecordKey(.task, task.id)] = .task(header)
            for step in task.steps {
                result[RecordKey(.taskStep, step.id)] = .taskStep(TaskStepEntry(step, owner: .task(task.id)))
            }
        }
        for session in snapshot.sessions { result[RecordKey(.focusSession, session.id)] = .focusSession(session) }
        for queue in snapshot.queues {
            result[RecordKey(.queue, queue.id)] = .queue(QueueHeader(queue))
            for (position, item) in queue.items.enumerated() {
                result[RecordKey(.queueItem, item.id)] = .queueItem(QueueEntry(
                    item, queueID: queue.id, position: position, carriedOverSeconds: baselines[item.id, default: 0]
                ))
                for step in item.steps {
                    result[RecordKey(.taskStep, step.id)] = .taskStep(TaskStepEntry(step, owner: .queueItem(item.id)))
                }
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
