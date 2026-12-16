import Foundation
import YishiCore

enum SyncPayload: Codable, Equatable, Sendable {
    case task(TaskItem)
    case taskStep(TaskStepEntry)
    case queue(QueueHeader)
    case queueItem(QueueEntry)
    case focusSession(FocusSession)

    var legacyDate: Date {
        switch self {
        case .task(let task): task.completedAt ?? task.createdAt
        case .taskStep: .distantPast
        case .queue(let queue): queue.createdAt
        case .queueItem(let item): item.completedAt ?? item.createdAt
        case .focusSession(let session): session.endedAt
        }
    }

    var value: any Encodable {
        switch self {
        case .task(let task): task
        case .taskStep(let entry): entry
        case .queue(let queue): queue
        case .queueItem(let item): item
        case .focusSession(let session): session
        }
    }

    var id: UUID {
        switch self {
        case .task(let task): task.id
        case .taskStep(let entry): entry.id
        case .queue(let queue): queue.id
        case .queueItem(let item): item.id
        case .focusSession(let session): session.id
        }
    }

    init(kind: RecordKind, data: Data) throws {
        let decoder = JSONDecoder()
        switch kind {
        case .task: self = .task(try decoder.decode(TaskItem.self, from: data))
        case .taskStep: self = .taskStep(try decoder.decode(TaskStepEntry.self, from: data))
        case .queue: self = .queue(try decoder.decode(QueueHeader.self, from: data))
        case .queueItem: self = .queueItem(try decoder.decode(QueueEntry.self, from: data))
        case .focusSession: self = .focusSession(try decoder.decode(FocusSession.self, from: data))
        }
    }
}

struct TaskStepEntry: Codable, Equatable, Sendable {
    let id: UUID
    let taskID: UUID
    let title: String
    let isDone: Bool
    let order: Double

    init(_ step: TaskStep, taskID: UUID) {
        id = step.id
        self.taskID = taskID
        title = step.title
        isDone = step.isDone
        order = step.order
    }

    var step: TaskStep {
        TaskStep(id: id, title: title, isDone: isDone, order: order)
    }
}

struct QueueHeader: Codable, Equatable, Sendable {
    let id: UUID
    let name: String
    let cadence: BudgetCadence
    let accent: QueueAccentToken
    let createdAt: Date
    // Writes explicitly send false to re-enable budgets. Older writers omit the key, so
    // CloudRecordMapper leaves the existing value in place when patching their updates.
    let budgetDisabled: Bool?

    init(_ queue: BudgetedQueue) {
        id = queue.id
        name = queue.name
        cadence = queue.cadence
        accent = queue.accent
        createdAt = queue.createdAt
        budgetDisabled = !queue.hasBudget
    }

    func queue(items: [QueueItem]) -> BudgetedQueue {
        BudgetedQueue(
            id: id, name: name, cadence: cadence, accent: accent, items: items,
            createdAt: createdAt, hasBudget: budgetDisabled != true
        )
    }
}

struct QueueEntry: Codable, Equatable, Sendable {
    let id: UUID
    let title: String
    let notes: String?
    let isCompleted: Bool
    let completedAt: Date?
    let createdAt: Date
    let queueID: UUID
    let position: Int
    let carriedOverSeconds: Double

    init(_ item: QueueItem, queueID: UUID, position: Int, carriedOverSeconds: Double) {
        id = item.id
        title = item.title
        notes = item.notes
        isCompleted = item.isCompleted
        completedAt = item.completedAt
        createdAt = item.createdAt
        self.queueID = queueID
        self.position = position
        self.carriedOverSeconds = carriedOverSeconds
    }

    func item(sessionSeconds: Double) -> QueueItem {
        QueueItem(
            id: id, title: title, notes: notes, spentSeconds: carriedOverSeconds + sessionSeconds,
            isCompleted: isCompleted, completedAt: completedAt, createdAt: createdAt
        )
    }
}
