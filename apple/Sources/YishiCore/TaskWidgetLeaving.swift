import Foundation

/// The tasks that a widget completed a moment ago. They keep their rows, checked, and all leave at the same time, so
/// no row moves while a person checks off several tasks.
struct TaskWidgetLeaving: Codable, Equatable, Sendable {
    static let visibleInterval: TimeInterval = 3
    /// The system draws an entry up to 1.6 seconds after its date. A tap in this time can still be meant for the row
    /// that stood there before.
    static let lateTapInterval: TimeInterval = 2

    struct Row: Codable, Equatable, Sendable {
        let task: TaskWidgetItem
        /// The next date of a repeating task takes over when the row leaves.
        let successorID: UUID?
    }

    let rows: [Row]
    let leavesAt: Date
    /// The list as the widgets showed it at the last of these taps.
    let order: [UUID]
    /// The task that stood first because its timer had stopped. A completion can end another timer, and then the
    /// snapshot names that one.
    let resumeID: UUID?

    func shows(at date: Date) -> Bool { date < leavesAt }

    /// The list with the completed tasks in it, before `arranged` puts them back in their place.
    func adding(to tasks: [TaskWidgetItem]) -> [TaskWidgetItem] {
        let hidden = Set(rows.compactMap(\.successorID))
        return tasks.filter { !hidden.contains($0.id) } + rows.map(\.task)
    }

    func arranged(_ items: PlanningListGroups<TaskWidgetItem>) -> PlanningListGroups<TaskWidgetItem> {
        let groups = items.prioritizingResume(resumeID)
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

    /// Nothing once the time is over, for late taps as well.
    func current(at date: Date) -> Self? {
        rows.isEmpty || date >= leavesAt.addingTimeInterval(Self.lateTapInterval) ? nil : self
    }

    func mapTasks(_ change: (TaskWidgetItem) -> TaskWidgetItem) -> Self {
        Self(
            rows: rows.map { Row(task: change($0.task), successorID: $0.successorID) },
            leavesAt: leavesAt, order: order, resumeID: resumeID
        )
    }
}

/// The completions behind the rows, kept for a second tap that takes one back.
struct WidgetCompletions {
    private(set) var notices: [CompletedTaskUndoNotice] = []
    private(set) var leavesAt = Date.distantPast
    private(set) var order: [UUID] = []
    private(set) var resumeID: UUID?
    /// The task whose completion runs now. The save inside it already has to include the row.
    private var runningID: UUID?

    /// - Parameter shown: The list that the widgets show at the time of the tap.
    mutating func begin(_ id: UUID, at date: Date, shown: PlanningListGroups<TaskWidgetItem>) {
        if date >= leavesAt { notices = [] }
        order = (shown.main + shown.later).map(\.id)
        resumeID = shown.resumeTask?.id
        runningID = id
    }

    /// The one rule for how long completed tasks stay: until 3 seconds after the last of these taps.
    mutating func add(_ notice: CompletedTaskUndoNotice) {
        guard notice.taskID == runningID else { return }
        notices.append(notice)
        leavesAt = notice.completedAt.addingTimeInterval(TaskWidgetLeaving.visibleInterval)
    }

    mutating func end() { runningID = nil }

    mutating func remove(_ id: UUID) { notices.removeAll { $0.taskID == id } }
}

extension TaskWidgetSnapshot {
    /// The time a row came to its present place, for the rows that moved up a moment ago.
    private func moves<Place: Equatable>(at date: Date, places: (Date) -> [UUID: Place]) -> [UUID: Date] {
        guard let leavesAt = leaving?.current(at: date)?.leavesAt, leavesAt <= date else { return [:] }
        let before = places(leavesAt.addingTimeInterval(-0.001))
        return places(leavesAt).filter { before[$0] != $1 }.mapValues { _ in leavesAt }
    }

    public func todayMoves(at date: Date, limit: Int, calendar: Calendar) -> [UUID: Date] {
        moves(at: date) { date in
            let rows = todayTasks(at: date, calendar: calendar).rows.prefix(limit)
            return Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($1.id, $0) })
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
        let rows = widgetCompletions.notices.compactMap { notice -> TaskWidgetLeaving.Row? in
            guard var task = tasks.first(where: { $0.id == notice.taskID && $0.isCompleted }) else { return nil }
            // The row looks as before, so it needs the values of the open task.
            task.isCompleted = false
            task.completedAt = nil
            let evaluation = PlanningEngine.evaluateSingle(task: task, estimate: estimate(for: task), now: now)
            return TaskWidgetLeaving.Row(
                task: TaskWidgetItem(
                    evaluation: evaluation, effort: effortPips(for: task, at: now).map(\.kind),
                    checklist: TaskWidgetItem.Checklist(task: task), completedAt: notice.completedAt
                ),
                successorID: notice.nextTaskID
            )
        }
        return TaskWidgetLeaving(
            rows: rows, leavesAt: widgetCompletions.leavesAt, order: widgetCompletions.order,
            resumeID: widgetCompletions.resumeID
        ).current(at: now)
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
        let shown = taskWidgetSnapshot(calendar: calendar).taskGroups(at: now, calendar: calendar, includingDone: true)
        widgetCompletions.begin(id, at: now, shown: shown)
        defer { widgetCompletions.end() }
        let completed = task.hasDoneAllSteps ? completeTaskWithDoneSteps(id) : completeTask(id)
        guard completed != nil, let undo = pendingUndoCompletion, undo.taskID == id else { return }
        dismissPendingUndoCompletion(id: undo.id)
    }

    /// A second tap on the circle while the row still stands there.
    public func undoWidgetCompletion(_ id: UUID) {
        tick()
        guard let notice = widgetCompletions.notices.last(where: { $0.taskID == id }),
              undoCompletion(notice) != nil else { return }
        widgetCompletions.remove(id)
    }
}
