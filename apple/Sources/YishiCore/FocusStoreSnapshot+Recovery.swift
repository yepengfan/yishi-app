import Foundation

extension FocusStoreSnapshot {
    /// The top-level keys of a data file, of both stores.
    package static let fileKeys = [
        "tasks", "queues", "sessions", "selectedTaskID", "selectedQueueID", "selectedQueueItemID", "selectedPresetMinutes",
        "hiddenCalendarIDs", "timer", "deletionInUndo", "sessionDeletionInUndo", "successorInUndo",
        "recovery", "cloudReplica", "cloudAccount", "cloudState",
        "cloudCatchUpCursor", "cloudRecordTypeVersion"
    ]

    /// Reads every record of a damaged file that can still be read.
    package static func salvage(_ file: DamagedJSON) -> Salvaged<Self> {
        var snapshot = Self(
            selectedTaskID: file.value(UUID.self, "selectedTaskID"),
            selectedQueueID: file.value(UUID.self, "selectedQueueID"),
            selectedQueueItemID: file.value(UUID.self, "selectedQueueItemID"),
            selectedPresetMinutes: file.value(Int.self, "selectedPresetMinutes") ?? FocusPreset.classic.minutes,
            hiddenCalendarIDs: Set(file.value([String].self, "hiddenCalendarIDs") ?? [])
        )
        snapshot.timer = file.value(Data.self, "timer").flatMap { try? JSONDecoder().decode(StoredFocusTimer.self, from: $0) }
        snapshot.deletionInUndo = file.value(TimerTarget.self, "deletionInUndo")
        snapshot.sessionDeletionInUndo = file.value(UUID.self, "sessionDeletionInUndo")
        snapshot.successorInUndo = file.value(TaskItem.self, "successorInUndo", dates: .iso8601)
        var records = file.value(FocusStorageRecovery.self, "recovery", dates: .iso8601)?.unread ?? []
        var damaged = file.contains("timer") && snapshot.timer == nil ? 1 : 0
        for (list, fields) in [
            (UnreadRecord.List.tasks, Set(["id", "title", "createdAt"])), (.queues, ["id", "name", "createdAt"]),
            (.sessions, ["id", "startedAt", "endedAt"])
        ] {
            let found = file.objects(list.rawValue, fields: fields)
            records += found.objects.map { UnreadRecord(list, position: $0.position, json: $0.json) }
            damaged += found.damaged
        }
        let unread = snapshot.restore(records).unread
        return Salvaged(snapshot, unread: unread, damaged: damaged)
    }

    /// Adds each record that this version can read. Returns the others, and how many were added.
    package mutating func restore(_ records: [UnreadRecord]) -> (unread: [UnreadRecord], restored: Int) {
        var restorer = RecordRestorer(snapshot: self)
        // A queue can bring items along, and a task or an item can bring steps along.
        for list in [UnreadRecord.List.tasks, .queues, .items, .steps, .sessions] {
            for record in records + restorer.found where record.list == list { restorer.add(record) }
        }
        self = restorer.snapshot
        return (restorer.unread + records.filter { $0.list == .syncEntries }, restorer.restored)
    }
}

private struct RecordRestorer {
    var snapshot: FocusStoreSnapshot
    /// Parts of a damaged record, handled after their owner.
    var found: [UnreadRecord] = []
    var unread: [UnreadRecord] = []
    var restored = 0
    private var ids: Set<UUID>

    init(snapshot: FocusStoreSnapshot) {
        self.snapshot = snapshot
        ids = Set(snapshot.tasks.map(\.id) + snapshot.queues.map(\.id) + snapshot.sessions.map(\.id))
    }

    mutating func add(_ record: UnreadRecord) {
        switch record.list {
        case .tasks: addTask(record)
        case .queues: addQueue(record)
        case .sessions: addSession(record)
        case .items: addItem(record)
        case .steps: addStep(record)
        case .syncEntries: break
        }
    }

    private mutating func addTask(_ record: UnreadRecord) {
        guard let read = read(TaskItem.self, record, parts: "steps", as: .steps) else { return }
        if ids.insert(read.value.id).inserted {
            snapshot.tasks.insert(read.value, at: min(record.position, snapshot.tasks.count))
            // Without its unknown value the task is usable, but the full record waits for a version that knows it.
            if read.isComplete { restored += 1 } else { unread.append(record) }
        } else if let index = snapshot.tasks.firstIndex(where: { $0.id == read.value.id }) {
            guard read.isComplete else {
                unread.append(record)
                return
            }
            var known = read.value
            known.reminder = nil
            // An edit since then wins over the record that was set aside.
            if snapshot.tasks[index] == known {
                snapshot.tasks[index] = read.value
                restored += 1
            }
        }
    }

    private mutating func addQueue(_ record: UnreadRecord) {
        guard let read = read(BudgetedQueue.self, record, parts: "items", as: .items),
              ids.insert(read.value.id).inserted else { return }
        snapshot.queues.insert(read.value, at: min(record.position, snapshot.queues.count))
        restored += 1
    }

    private mutating func addSession(_ record: UnreadRecord) {
        guard let read = read(FocusSession.self, record), ids.insert(read.value.id).inserted else { return }
        snapshot.sessions.insert(read.value, at: min(record.position, snapshot.sessions.count))
        restored += 1
    }

    private mutating func addItem(_ record: UnreadRecord) {
        guard let queue = snapshot.queues.firstIndex(where: { $0.id == record.owner }) else {
            unread.append(record)
            return
        }
        guard let read = read(QueueItem.self, record, parts: "steps", as: .steps),
              !snapshot.queues[queue].items.contains(where: { $0.id == read.value.id }) else { return }
        snapshot.queues[queue].items.insert(read.value, at: min(record.position, snapshot.queues[queue].items.count))
        restored += 1
    }

    private mutating func addStep(_ record: UnreadRecord) {
        guard let read = read(TaskStep.self, record) else { return }
        func added(to steps: [TaskStep]) -> [TaskStep] {
            steps.contains { $0.id == read.value.id } ? steps : (steps + [read.value]).orderedSteps()
        }
        if let task = snapshot.tasks.firstIndex(where: { $0.id == record.owner }) {
            snapshot.tasks[task].steps = added(to: snapshot.tasks[task].steps)
            restored += 1
            return
        }
        for queue in snapshot.queues.indices {
            guard let item = snapshot.queues[queue].items.firstIndex(where: { $0.id == record.owner }) else { continue }
            snapshot.queues[queue].items[item].steps = added(to: snapshot.queues[queue].items[item].steps)
            restored += 1
            return
        }
        unread.append(record)
    }

    /// Decodes a record. When only one of its parts is the problem, decodes it without its parts and keeps those apart.
    private mutating func read<Value: Decodable>(
        _ type: Value.Type, _ record: UnreadRecord, parts key: String? = nil, as list: UnreadRecord.List? = nil
    ) -> (value: Value, isComplete: Bool)? {
        if let read = try? JSONDecoder.read(type, from: record.json, dates: .iso8601) { return read }
        guard let key, let list, var fields = try? JSONSerialization.jsonObject(with: record.json) as? [String: Any],
              let parts = fields[key] as? [Any], !parts.isEmpty,
              let owner = (fields["id"] as? String).flatMap(UUID.init(uuidString:)) else {
            unread.append(record)
            return nil
        }
        fields[key] = [Any]()
        guard let json = try? JSONSerialization.data(withJSONObject: fields),
              let read = try? JSONDecoder.read(type, from: json, dates: .iso8601) else {
            unread.append(record)
            return nil
        }
        found += parts.enumerated().compactMap { position, part in
            (try? JSONSerialization.data(withJSONObject: part, options: .fragmentsAllowed)).map {
                UnreadRecord(list, owner: owner, position: position, json: $0)
            }
        }
        return read
    }
}
