import CloudKit
import Foundation

enum CloudRecordMapper {
    private enum MappingError: Error { case invalidRecord, invalidPayload }

    static func makeRecord(
        _ entity: SyncEntity, zone: CKRecordZone.ID, base: CKRecord? = nil
    ) throws -> CKRecord {
        let id = CKRecord.ID(recordName: entity.key.name, zoneID: zone)
        let record = base ?? CKRecord(recordType: entity.key.kind.rawValue, recordID: id)
        record["modifiedAt"] = entity.modifiedAt
        record["revision"] = entity.revision.uuidString
        record["schemaVersion"] = max(1, record["schemaVersion"] as? Int ?? 1)
        record["isDeleted"] = entity.payload == nil ? 1 : 0
        if entity.key.kind == .taskStep {
            let owner: StepOwner? = if case .taskStep(let entry) = entity.payload { entry.owner } else { nil }
            for field in ["task", "queueItem"] where field != owner?.referenceField && record[field] != nil {
                // Leave fields a record never had untouched, so task steps save before the
                // production schema gains the queue item reference.
                record[field] = nil
            }
            if let owner {
                let parent = CKRecord.ID(recordName: owner.key.name, zoneID: zone)
                record[owner.referenceField] = CKRecord.Reference(recordID: parent, action: .none)
            }
        }
        let updated = try entity.payload.map { try JSONEncoder().encode($0.value) }
            ?? (entity.isRecurrenceUndo == true ? JSONSerialization.data(withJSONObject: ["recurrenceUndo": true]) : nil)
        if let existing = record["payload"] as? Data {
            record["payload"] = try mergePayload(updated, into: existing, kind: entity.key.kind)
        } else {
            record["payload"] = updated
        }
        return record
    }

    static func entity(from record: CKRecord) throws -> SyncEntity {
        guard let key = RecordKey(name: record.recordID.recordName), key.kind.rawValue == record.recordType,
              let timestamp = record["modifiedAt"] as? Double, timestamp.isFinite,
              let revision = (record["revision"] as? String).flatMap(UUID.init(uuidString:)),
              let deleted = record["isDeleted"] as? Int else { throw MappingError.invalidRecord }
        if deleted == 1 {
            let fields = (record["payload"] as? Data).flatMap { try? object($0) }
            let isUndo = (key.kind == .task || key.kind == .taskStep) && fields?["recurrenceUndo"] as? Bool == true
            return SyncEntity(
                key: key, modifiedAt: timestamp, revision: revision, payload: nil, isRecurrenceUndo: isUndo ? true : nil
            )
        }
        guard deleted == 0, let data = record["payload"] as? Data else { throw MappingError.invalidRecord }
        let payload = try SyncPayload(kind: key.kind, data: data)
        guard payload.id == key.id else { throw MappingError.invalidRecord }
        if case .taskStep(let entry) = payload {
            guard let owner = entry.owner, let parent = record[owner.referenceField] as? CKRecord.Reference,
                  parent.recordID.recordName == owner.key.name,
                  parent.recordID.zoneID == record.recordID.zoneID else { throw MappingError.invalidRecord }
        }
        return SyncEntity(key: key, modifiedAt: timestamp, revision: revision, payload: payload)
    }

    private static func mergePayload(_ data: Data?, into existing: Data, kind: RecordKind) throws -> Data? {
        var fields = try object(existing)
        let updated = try data.map(object) ?? [:]
        // Codable omits nil optionals. A tombstone also clears the known model fields.
        for key in knownKeys(kind) where updated[key] == nil { fields.removeValue(forKey: key) }
        for (key, value) in updated {
            if key == "cadence",
               let old = fields[key] as? [String: [String: Any]],
               let new = value as? [String: [String: Any]],
               let entry = new.first, let matching = old[entry.key] {
                fields[key] = [entry.key: matching.merging(entry.value) { _, replacement in replacement }]
            } else {
                fields[key] = value
            }
        }
        return fields.isEmpty ? nil : try JSONSerialization.data(withJSONObject: fields)
    }

    private static func object(_ data: Data) throws -> [String: Any] {
        guard let fields = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw MappingError.invalidPayload
        }
        return fields
    }

    private static func knownKeys(_ kind: RecordKind) -> [String] {
        switch kind {
        case .task:
            ["id", "title", "estimatedPomodoros", "importanceScore", "deadline", "userOverrideMinutes",
             "isCompleted", "createdAt", "completedAt", "isDueAllDay", "reminder", "notes", "recurrence",
             "recurrenceSeriesID", "recurrencePredecessorID", "recurrenceUndo", "dailyOrderPosition"]
        case .taskStep:
            ["id", "taskID", "queueItemID", "parentStepID", "title", "notes", "isDone", "order", "recurrenceUndo"]
        case .queue:
            ["id", "name", "cadence", "accent", "createdAt"]
        case .queueItem:
            ["id", "title", "notes", "isCompleted", "completedAt", "createdAt", "queueID", "position", "carriedOverSeconds"]
        case .focusSession:
            ["id", "taskID", "taskTitle", "startedAt", "endedAt", "plannedSeconds", "actualSeconds", "outcome",
             "queueID", "queueItemID", "pauses"]
        }
    }
}
