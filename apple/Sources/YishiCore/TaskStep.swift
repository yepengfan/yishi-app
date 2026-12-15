import Foundation

public struct TaskStep: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var isDone: Bool
    public var order: Double

    public init(id: UUID = UUID(), title: String, isDone: Bool = false, order: Double) {
        self.id = id
        self.title = title
        self.isDone = isDone
        self.order = order
    }

    package static func pastedTitles(_ text: String) -> [String] {
        text.components(separatedBy: .newlines).compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let title = trimmed.replacingOccurrences(
                of: #"^(?:[-*•]\s*|[0-9]+[.)](?:\s+|$))"#, with: "", options: .regularExpression
            ).trimmingCharacters(in: .whitespaces)
            return title.isEmpty ? nil : title
        }
    }
}

extension TaskItem {
    public var nextStep: TaskStep? { steps.first { !$0.isDone } }

    public var doneStepCount: Int { steps.count(where: \.isDone) }

    package var hasDoneAllSteps: Bool { !steps.isEmpty && nextStep == nil }
}

extension Array where Element == TaskStep {
    package func orderedSteps() -> Self {
        sorted { ($0.order, $0.id.uuidString) < ($1.order, $1.id.uuidString) }
    }

    package mutating func appendStepTitles(_ titles: [String]) {
        let added = titles.compactMap { title -> TaskStep? in
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : TaskStep(title: trimmed, order: 0)
        }
        guard !added.isEmpty else { return }
        let start = count
        append(contentsOf: added)
        assignStepOrder(in: start..<count)
    }

    package mutating func editStepTitle(_ id: UUID, title: String) {
        guard let index = firstIndex(where: { $0.id == id }) else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            remove(at: index)
        } else {
            self[index].title = trimmed
        }
    }

    package mutating func insertEmptyStep(after id: UUID) -> UUID? {
        guard let index = firstIndex(where: { $0.id == id }) else { return nil }
        let insertion = index + 1
        let draft = TaskStep(title: "", order: 0)
        insert(draft, at: insertion)
        assignStepOrder(in: insertion..<(insertion + 1))
        return draft.id
    }

    package mutating func moveSteps(from offsets: IndexSet, to destination: Int) {
        guard !offsets.isEmpty else { return }
        let oldIDs = map(\.id)
        let moved = offsets.map { self[$0] }
        for index in offsets.reversed() { remove(at: index) }
        let insertion = destination - offsets.count(where: { $0 < destination })
        insert(contentsOf: moved, at: insertion)
        if map(\.id) != oldIDs {
            assignStepOrder(in: insertion..<(insertion + moved.count))
        }
    }

    private mutating func assignStepOrder(in changed: Range<Int>) {
        let spacing = Double(changed.count + 1)
        let upper = changed.upperBound < count ? self[changed.upperBound].order : nil
        let lower = changed.lowerBound > 0 ? self[changed.lowerBound - 1].order : (upper ?? spacing - 1) - spacing
        let limit = upper ?? lower + spacing
        let stride = (limit - lower) / spacing
        let orders = (1...changed.count).map { lower + Double($0) * stride }
        let boundaries = [lower] + orders + [limit]
        // Leave neighboring records untouched unless there is no representable gap between them.
        if zip(boundaries, boundaries.dropFirst()).allSatisfy({ $0.isFinite && $0 < $1 }) {
            for (index, order) in zip(changed, orders) { self[index].order = order }
        } else {
            for index in indices { self[index].order = Double(index) }
        }
    }

    /// Apply the editor's changes to the current steps, which can change during CloudKit fetches.
    package func applyingStepEdits(from original: Self, to edited: Self) -> Self {
        let originalByID = Dictionary(uniqueKeysWithValues: original.map { ($0.id, $0) })
        let editedByID = Dictionary(uniqueKeysWithValues: edited.map { ($0.id, $0) })
        var result = compactMap { step -> TaskStep? in
            guard let before = originalByID[step.id] else { return step }
            guard let after = editedByID[step.id] else { return nil }
            return TaskStep(
                id: step.id,
                title: before.title == after.title ? step.title : after.title,
                isDone: before.isDone == after.isDone ? step.isDone : after.isDone,
                order: before.order == after.order ? step.order : after.order
            )
        }
        result.append(contentsOf: edited.filter { originalByID[$0.id] == nil })
        return result.orderedSteps()
    }
}
