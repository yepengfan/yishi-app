import Foundation

/// The tasks that a widget completed a moment ago. Each one keeps its row, checked, for a few seconds.
struct TaskWidgetLeaving: Codable, Equatable, Sendable {
    static let visibleInterval: TimeInterval = 3
    /// The system draws an entry up to 1.6 seconds after its date. A tap in this time can still be meant for the row
    /// that stood there before.
    static let lateTapInterval: TimeInterval = 2

    struct Row: Codable, Equatable, Sendable {
        let task: TaskWidgetItem
        let leavesAt: Date
        /// The next date of a repeating task takes over when the row leaves.
        let successorID: UUID?
    }

    let rows: [Row]
    /// The list as it was before the first of these taps.
    let order: [UUID]

    func shows(at date: Date) -> Bool { rows.contains { $0.leavesAt > date } }

    /// The list with the completed tasks in it, before `arranged` puts them back in their place.
    func adding(to tasks: [TaskWidgetItem], at date: Date) -> [TaskWidgetItem] {
        let visible = rows.filter { $0.leavesAt > date }
        let hidden = Set(visible.compactMap(\.successorID))
        return tasks.filter { !hidden.contains($0.id) } + visible.map(\.task)
    }

    func arranged(_ groups: PlanningListGroups<TaskWidgetItem>) -> PlanningListGroups<TaskWidgetItem> {
        let places = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        func sorted(_ items: [TaskWidgetItem]) -> [TaskWidgetItem] {
            items.enumerated()
                .map { (item: $1, place: places[$1.id] ?? .max, index: $0) }
                .sorted { ($0.place, $0.index) < ($1.place, $1.index) }
                .map(\.item)
        }
        return PlanningListGroups(
            today: sorted(groups.today), undated: sorted(groups.undated), later: sorted(groups.later),
            hasManualTodayOrder: groups.hasManualTodayOrder, resumeTask: groups.resumeTask
        )
    }

    /// Without the rows whose time is over, for taps as well.
    func current(at date: Date) -> Self? {
        let rows = rows.filter { $0.leavesAt.addingTimeInterval(Self.lateTapInterval) > date }
        return rows.isEmpty ? nil : Self(rows: rows, order: order)
    }

    func recalculated(at date: Date, calendar: Calendar) -> Self {
        Self(rows: rows.map { row in
            Row(task: row.task.recalculated(at: date, calendar: calendar), leavesAt: row.leavesAt, successorID: row.successorID)
        }, order: order)
    }
}

/// The completions behind the rows, kept for a second tap that takes one back.
struct WidgetCompletions {
    struct Row {
        let notice: CompletedTaskUndoNotice
        var leavesAt: Date
    }

    private(set) var rows: [Row] = []
    private(set) var order: [UUID] = []
    /// The task whose completion runs now. The save inside it already has to include the row.
    private var runningID: UUID?

    /// - Parameter shown: The list that the widgets show at the time of the tap.
    mutating func begin(_ id: UUID, at date: Date, shown: [UUID]) {
        if !rows.contains(where: { $0.leavesAt > date }) { rows = [] }
        order = shown
        runningID = id
    }

    /// The one rule for how long a completed task stays: every task has its own time.
    mutating func add(_ notice: CompletedTaskUndoNotice) {
        guard notice.taskID == runningID else { return }
        rows.append(Row(notice: notice, leavesAt: notice.completedAt.addingTimeInterval(TaskWidgetLeaving.visibleInterval)))
    }

    mutating func end() { runningID = nil }

    mutating func remove(_ id: UUID) { rows.removeAll { $0.notice.taskID == id } }
}

extension TaskWidgetSnapshot {
    /// The time a row came to its present place, for the rows that moved up a moment ago.
    private func moves<Place: Equatable>(at date: Date, places: (Date) -> [UUID: Place]) -> [UUID: Date] {
        guard let leaving = leaving?.current(at: date) else { return [:] }
        var moves: [UUID: Date] = [:]
        for leavesAt in Set(leaving.rows.map(\.leavesAt)).sorted() where leavesAt <= date {
            let before = places(leavesAt.addingTimeInterval(-0.001))
            for (id, place) in places(leavesAt) where before[id] != place { moves[id] = leavesAt }
        }
        return moves
    }

    /// - Parameter isCentered: Whether a shorter list moves all of its rows.
    public func todayMoves(at date: Date, limit: Int, isCentered: Bool, calendar: Calendar) -> [UUID: Date] {
        moves(at: date) { date in
            let rows = todayTasks(at: date, calendar: calendar).rows.prefix(limit)
            return Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($1.id, [$0, isCentered ? rows.count : 0]) })
        }
    }

    public func nextMoves(at date: Date, calendar: Calendar) -> [UUID: Date] {
        moves(at: date) { date in
            let rows = nextTasks(at: date, calendar: calendar, includingDone: true)
            return Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($1.id, $0) })
        }
    }

    public func quadrantMoves(at date: Date, limit: Int, calendar: Calendar) -> [UUID: Date] {
        moves(at: date) { date in
            let buckets = quadrantBuckets(at: date, calendar: calendar, limit: limit)
            return Dictionary(uniqueKeysWithValues: buckets.flatMap { quadrant, bucket in
                bucket.visible.enumerated().map { ($1.id, "\(quadrant.rawValue) \($0)") }
            })
        }
    }
}

extension PomodoroEngine {
    /// The rows of tasks that are still completed. A change from another device can take a completion back.
    func leavingWidgetTasks(at now: Date) -> TaskWidgetLeaving? {
        let rows = widgetCompletions.rows.compactMap { completion -> TaskWidgetLeaving.Row? in
            guard var task = tasks.first(where: { $0.id == completion.notice.taskID && $0.isCompleted }) else { return nil }
            // The row looks as before, so it needs the values of the open task.
            task.isCompleted = false
            task.completedAt = nil
            let evaluation = PlanningEngine.evaluateSingle(task: task, estimate: estimate(for: task), now: now)
            return TaskWidgetLeaving.Row(
                task: TaskWidgetItem(
                    evaluation: evaluation, effort: effortPips(for: task, at: now).map(\.kind),
                    checklist: TaskWidgetItem.Checklist(task: task), completedAt: completion.notice.completedAt
                ),
                leavesAt: completion.leavesAt, successorID: completion.notice.nextTaskID
            )
        }
        return TaskWidgetLeaving(rows: rows, order: widgetCompletions.order).current(at: now)
    }

    /// Whether a tap came so soon after its row had moved up that it was meant for the row before it.
    package func ignoresWidgetTap(onRowMovedAt movedAt: Date?) -> Bool {
        guard let movedAt else { return false }
        return (0..<TaskWidgetLeaving.lateTapInterval).contains(currentDate.timeIntervalSince(movedAt))
    }

    /// - Parameters:
    ///   - displayedStepID: The step that the circle of the widget checks, or nil when it completes the task.
    ///   - movedAt: The time the row came to its place, if that was a moment ago.
    public func completeWidgetTask(
        _ id: UUID, displayedStepID: UUID? = nil, movedAt: Date? = nil, calendar: Calendar = .current
    ) {
        tick()
        guard !ignoresWidgetTap(onRowMovedAt: movedAt),
              let task = tasks.first(where: { $0.id == id && $0.isOpenForPlanning }),
              task.nextStep?.id == displayedStepID else { return }
        if let displayedStepID {
            checkStep(displayedStepID, in: .task(id), offersUndo: false)
            return
        }
        let now = currentDate
        let shown = taskWidgetSnapshot(calendar: calendar).nextTasks(at: now, calendar: calendar, includingDone: true)
        widgetCompletions.begin(id, at: now, shown: shown.map(\.id))
        defer { widgetCompletions.end() }
        let completed = task.hasDoneAllSteps ? completeTaskWithDoneSteps(id) : completeTask(id)
        guard completed != nil, let undo = pendingUndoCompletion, undo.taskID == id else { return }
        dismissPendingUndoCompletion(id: undo.id)
    }

    /// A second tap on the circle while the row still stands there.
    public func undoWidgetCompletion(_ id: UUID) {
        tick()
        guard let completion = widgetCompletions.rows.last(where: { $0.notice.taskID == id }),
              undoCompletion(completion.notice) != nil else { return }
        widgetCompletions.remove(id)
    }
}
