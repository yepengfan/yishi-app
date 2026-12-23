import Foundation

/// A light task inside a task or queue item. Steps nest without a depth limit through `parentID`,
/// carry notes, and never appear on the radar or in queues on their own.
public struct TaskStep: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var isDone: Bool
    /// Position among siblings that share the same `parentID`.
    public var order: Double
    public var notes: String
    /// The containing step, or nil for a step at the top of its task or queue item.
    public var parentID: UUID?

    public init(
        id: UUID = UUID(), title: String, isDone: Bool = false, order: Double, notes: String = "", parentID: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.isDone = isDone
        self.order = order
        self.notes = notes
        self.parentID = parentID
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, isDone, order, notes, parentID
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        isDone = try container.decode(Bool.self, forKey: .isDone)
        order = try container.decode(Double.self, forKey: .order)
        // Steps saved before nesting have neither key and migrate as top-level steps without notes.
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        parentID = try container.decodeIfPresent(UUID.self, forKey: .parentID)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(isDone, forKey: .isDone)
        try container.encode(order, forKey: .order)
        if !notes.isEmpty { try container.encode(notes, forKey: .notes) }
        try container.encodeIfPresent(parentID, forKey: .parentID)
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

/// Checked steps among the top-level steps of a task or queue item.
public struct StepProgress: Equatable, Sendable {
    public let done: Int
    public let total: Int

    public init(done: Int, total: Int) {
        self.done = done
        self.total = total
    }
}

/// The steps one check turned on, so the check can be undone exactly.
public struct StepCheckChange: Equatable, Sendable {
    public let stepID: UUID
    public let changedIDs: [UUID]
    /// True when the step still had unchecked descendants, which were checked with it.
    public let checkedDescendants: Bool
    /// The highest ancestor checked automatically because all of its children were done.
    public let autoCheckedAncestorID: UUID?
}

/// Shared step readouts for tasks and queue items.
public protocol StepContainer {
    var steps: [TaskStep] { get }
}

extension StepContainer {
    /// The deepest first unchecked step, found depth first.
    public var nextStep: TaskStep? { steps.currentStep }

    /// The titles of the current step's ancestors, outermost first.
    public var nextStepPath: [String] {
        guard let step = nextStep else { return [] }
        return steps.ancestors(of: step.id).map(\.title)
    }

    public var stepProgress: StepProgress { steps.topLevelProgress }

    public var doneStepCount: Int { stepProgress.done }

    package var hasDoneAllSteps: Bool { steps.hasDoneAllTopLevelSteps }
}

extension TaskItem: StepContainer {}
extension QueueItem: StepContainer {}

extension Array where Element == TaskStep {
    // MARK: Tree readouts

    public func step(_ id: UUID) -> TaskStep? { first { $0.id == id } }

    public func children(of parentID: UUID?) -> Self {
        filter { $0.parentID == parentID }.orderedSteps()
    }

    public var topLevelSteps: Self { children(of: nil) }

    public var topLevelProgress: StepProgress {
        let top = topLevelSteps
        return StepProgress(done: top.count(where: \.isDone), total: top.count)
    }

    public var hasDoneAllTopLevelSteps: Bool {
        let top = topLevelSteps
        return !top.isEmpty && top.allSatisfy(\.isDone)
    }

    public var currentStep: TaskStep? {
        var current: TaskStep?
        var visited: Set<UUID> = []
        while let next = children(of: current?.id).first(where: { !$0.isDone }), visited.insert(next.id).inserted {
            current = next
        }
        return current
    }

    /// Ancestors of a step, outermost first.
    public func ancestors(of id: UUID) -> Self {
        var result: Self = []
        var visited: Set<UUID> = [id]
        var parentID = step(id)?.parentID
        while let id = parentID, visited.insert(id).inserted, let parent = step(id) {
            result.insert(parent, at: 0)
            parentID = parent.parentID
        }
        return result
    }

    public func descendantIDs(of id: UUID) -> Set<UUID> {
        let byParent = Dictionary(grouping: self) { $0.parentID }
        var result: Set<UUID> = []
        var pending = [id]
        while let next = pending.popLast() {
            for child in byParent[next, default: []] where result.insert(child.id).inserted {
                pending.append(child.id)
            }
        }
        return result
    }

    package func orderedSteps() -> Self {
        sorted { ($0.order, $0.id.uuidString) < ($1.order, $1.id.uuidString) }
    }

    /// Steps whose parent chain reaches the top level. Steps whose parent is missing stay hidden until it
    /// arrives, and a parent cycle from concurrent edits is broken at its lowest identifier.
    package func attachedSteps() -> Self {
        var byID = Dictionary(map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var isAttached: [UUID: Bool] = [:]
        for start in byID.keys.sorted(by: { $0.uuidString < $1.uuidString }) {
            var path: [UUID] = []
            var cursor: UUID? = start
            var attached = false
            while true {
                guard let id = cursor else {
                    attached = true
                    break
                }
                if let known = isAttached[id] {
                    attached = known
                    break
                }
                guard let step = byID[id] else { break }
                if let loopStart = path.firstIndex(of: id) {
                    if let root = path[loopStart...].min(by: { $0.uuidString < $1.uuidString }) {
                        byID[root]?.parentID = nil
                    }
                    path.removeAll()
                    cursor = start
                    continue
                }
                path.append(id)
                cursor = step.parentID
            }
            for id in path { isAttached[id] = attached }
        }
        return byID.values.filter { isAttached[$0.id] == true }.orderedSteps()
    }

    // MARK: Checking

    /// Checks a step, its open descendants, and every ancestor whose children are now all checked.
    package mutating func checkStep(_ id: UUID) -> StepCheckChange? {
        guard let index = firstIndex(where: { $0.id == id }), !self[index].isDone else { return nil }
        var changed = [id]
        self[index].isDone = true
        let descendants = descendantIDs(of: id)
        for position in indices where descendants.contains(self[position].id) && !self[position].isDone {
            self[position].isDone = true
            changed.append(self[position].id)
        }
        let checkedDescendants = changed.count > 1
        var autoChecked: UUID?
        var parentID = self[index].parentID
        while let current = parentID, let parent = firstIndex(where: { $0.id == current }), !self[parent].isDone,
              children(of: current).allSatisfy(\.isDone) {
            self[parent].isDone = true
            changed.append(current)
            autoChecked = current
            parentID = self[parent].parentID
        }
        return StepCheckChange(
            stepID: id, changedIDs: changed, checkedDescendants: checkedDescendants, autoCheckedAncestorID: autoChecked
        )
    }

    /// Unchecks a step and every checked ancestor, which can no longer be complete.
    package mutating func uncheckStep(_ id: UUID) {
        guard let index = firstIndex(where: { $0.id == id }) else { return }
        let ancestors = Set(ancestors(of: id).map(\.id))
        self[index].isDone = false
        for position in indices where ancestors.contains(self[position].id) { self[position].isDone = false }
    }

    package mutating func revertCheck(_ change: StepCheckChange) {
        let changed = Set(change.changedIDs)
        for index in indices where changed.contains(self[index].id) { self[index].isDone = false }
        // The steps may have moved since the check, so the rule is applied again along each reverted chain.
        for id in change.changedIDs where step(id) != nil { settleChecks(from: id) }
    }

    // MARK: Editing

    /// Adds open steps under a parent, which reopens the parent and its checked ancestors.
    package mutating func appendStepTitles(_ titles: [String], under parentID: UUID? = nil) {
        if let parentID, step(parentID) == nil { return }
        let before = count
        editSiblings(under: parentID) { $0.appendFlatTitles(titles) }
        if count > before { settleChecks(from: parentID) }
    }

    package mutating func editStepTitle(_ id: UUID, title: String) {
        guard let index = firstIndex(where: { $0.id == id }) else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            deleteStep(id)
        } else {
            self[index].title = trimmed
        }
    }

    package mutating func editStepNotes(_ id: UUID, notes: String) {
        guard let index = firstIndex(where: { $0.id == id }) else { return }
        self[index].notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Removes a step together with all of its descendants. A parent whose remaining children are all
    /// checked becomes checked.
    package mutating func deleteStep(_ id: UUID) {
        let parentID = step(id)?.parentID
        let removed = descendantIDs(of: id).union([id])
        removeAll { removed.contains($0.id) }
        settleChecks(from: parentID)
    }

    /// Moves steps among the children of one parent; offsets refer to `children(of: parentID)`.
    package mutating func moveSteps(from offsets: IndexSet, to destination: Int, under parentID: UUID? = nil) {
        editSiblings(under: parentID) { $0.moveFlatSteps(from: offsets, to: destination) }
    }

    /// Makes a step the last child of the sibling above it, then re-applies the check rules to its new parent.
    @discardableResult
    package mutating func indentStep(_ id: UUID) -> Bool {
        guard let moving = step(id) else { return false }
        let siblings = children(of: moving.parentID)
        guard let position = siblings.firstIndex(where: { $0.id == id }), position > 0 else { return false }
        let newParent = siblings[position - 1].id
        removeAll { $0.id == id }
        editSiblings(under: newParent) { children in
            children.append(moving)
            children.assignStepOrder(in: (children.count - 1)..<children.count)
        }
        settleChecks(from: newParent)
        return true
    }

    /// Moves a step out of its parent, right after that parent, then re-applies the check rules to the old parent.
    @discardableResult
    package mutating func outdentStep(_ id: UUID) -> Bool {
        guard let moving = step(id), let parentID = moving.parentID, let parent = step(parentID) else { return false }
        removeAll { $0.id == id }
        editSiblings(under: parent.parentID) { siblings in
            let insertion = (siblings.firstIndex { $0.id == parentID } ?? siblings.count - 1) + 1
            siblings.insert(moving, at: insertion)
            siblings.assignStepOrder(in: insertion..<(insertion + 1))
        }
        settleChecks(from: parentID)
        return true
    }

    /// Apply the editor's changes to the current steps, which can change during CloudKit fetches.
    package func applyingStepEdits(from original: Self, to edited: Self) -> Self {
        let originalByID = Dictionary(uniqueKeysWithValues: original.map { ($0.id, $0) })
        let editedByID = Dictionary(uniqueKeysWithValues: edited.map { ($0.id, $0) })
        func merged<Value: Equatable>(_ path: KeyPath<TaskStep, Value>, _ current: TaskStep, _ before: TaskStep,
                                      _ after: TaskStep) -> Value {
            before[keyPath: path] == after[keyPath: path] ? current[keyPath: path] : after[keyPath: path]
        }
        var result = compactMap { step -> TaskStep? in
            guard let before = originalByID[step.id] else { return step }
            guard let after = editedByID[step.id] else { return nil }
            return TaskStep(
                id: step.id,
                title: merged(\.title, step, before, after),
                isDone: merged(\.isDone, step, before, after),
                order: merged(\.order, step, before, after),
                notes: merged(\.notes, step, before, after),
                parentID: merged(\.parentID, step, before, after)
            )
        }
        result.append(contentsOf: edited.filter { originalByID[$0.id] == nil })
        // A step added elsewhere under a step this editor deleted goes with its parent.
        return result.attachedSteps()
    }

    /// Unchecked copies for the next occurrence of a repeating task, with identities scoped to it.
    package func resetForNextOccurrence(_ successorID: (UUID) -> UUID) -> Self {
        map { step in
            TaskStep(
                id: successorID(step.id), title: step.title, order: step.order, notes: step.notes,
                parentID: step.parentID.map(successorID)
            )
        }
    }

    /// After a step moves in or out of a parent, a parent is checked exactly when all of its children are,
    /// from that parent up to the top level. A step left without children keeps its own check.
    private mutating func settleChecks(from parentID: UUID?) {
        var visited: Set<UUID> = []
        var current = parentID
        while let id = current, visited.insert(id).inserted, let index = firstIndex(where: { $0.id == id }) {
            let children = children(of: id)
            if !children.isEmpty { self[index].isDone = children.allSatisfy(\.isDone) }
            current = self[index].parentID
        }
    }

    // MARK: One level

    private mutating func editSiblings(under parentID: UUID?, _ body: (inout Self) -> Void) {
        var siblings = children(of: parentID)
        let before = Set(siblings.map(\.id))
        body(&siblings)
        let touched = before.union(siblings.map(\.id))
        removeAll { touched.contains($0.id) }
        append(contentsOf: siblings.map { step in
            var step = step
            step.parentID = parentID
            return step
        })
        self = orderedSteps()
    }

    private mutating func appendFlatTitles(_ titles: [String]) {
        let added = titles.compactMap { title -> TaskStep? in
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : TaskStep(title: trimmed, order: 0)
        }
        guard !added.isEmpty else { return }
        let start = count
        append(contentsOf: added)
        assignStepOrder(in: start..<count)
    }

    private mutating func moveFlatSteps(from offsets: IndexSet, to destination: Int) {
        guard !offsets.isEmpty, offsets.allSatisfy(indices.contains) else { return }
        let oldIDs = map(\.id)
        let moved = offsets.map { self[$0] }
        for index in offsets.reversed() { remove(at: index) }
        let insertion = Swift.min(count, destination - offsets.count(where: { $0 < destination }))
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
}
