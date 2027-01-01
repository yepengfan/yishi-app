import Foundation

public struct TaskWidgetItem: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let deadline: Date?
    public let isDueAllDay: Bool
    public let quadrant: EisenhowerQuadrant
    public private(set) var radarX: Double
    public let radarY: Double
    public let effort: [EffortPip.Kind]
    public let checklist: Checklist?
    /// Set only on a task that a widget completed a moment ago.
    private let completedAt: Date?
    let dailyOrderPosition: DailyTaskOrderPosition?
    private let createdAt: Date
    private let importance: Double
    private let estimate: DurationEstimate

    public struct Checklist: Codable, Equatable, Sendable {
        /// The deepest first unchecked step, which the widget's circle checks.
        public let next: TaskStep?
        public let done: Int
        public let total: Int

        init?(task: TaskItem) {
            guard !task.steps.isEmpty else { return nil }
            next = task.nextStep
            done = task.stepProgress.done
            total = task.stepProgress.total
        }
    }

    public var isDone: Bool { completedAt != nil }

    init(
        evaluation: PlannedTaskEvaluation, effort: [EffortPip.Kind], checklist: Checklist?, completedAt: Date? = nil
    ) {
        let task = evaluation.task
        id = task.id
        title = task.title
        deadline = task.deadline
        isDueAllDay = task.isDueAllDay
        quadrant = evaluation.quadrant
        radarX = evaluation.radarX
        radarY = evaluation.radarY
        self.effort = effort
        self.checklist = checklist
        self.completedAt = completedAt
        dailyOrderPosition = task.dailyOrderPosition
        createdAt = task.createdAt
        importance = task.importanceScore
        estimate = evaluation.estimate
    }

    fileprivate func withoutTimePosition() -> Self {
        var item = self
        item.radarX = 0
        return item
    }

    func evaluate(at date: Date, calendar: Calendar) -> PlannedTaskEvaluation {
        var task = TaskItem(
            id: id, title: title, importanceScore: importance, deadline: deadline, isDueAllDay: isDueAllDay,
            createdAt: createdAt
        )
        task.dailyOrderPosition = dailyOrderPosition
        return PlanningEngine.evaluateSingle(task: task, estimate: estimate, now: date, calendar: calendar)
    }

    func recalculated(at date: Date, calendar: Calendar) -> Self {
        Self(
            evaluation: evaluate(at: date, calendar: calendar), effort: effort, checklist: checklist, completedAt: completedAt
        )
    }

    public func displayDeadline(calendar: Calendar) -> Date? {
        guard let deadline, isDueAllDay else { return deadline }
        return TaskItem.localDate(forEncodedAllDay: deadline, calendar: calendar)
    }

    public func isOverdue(at date: Date, calendar: Calendar) -> Bool {
        guard let deadline = displayDeadline(calendar: calendar) else { return false }
        return isDueAllDay ? calendar.startOfDay(for: deadline) < calendar.startOfDay(for: date) : deadline <= date
    }
}

public struct TaskWidgetSnapshot: Codable, Equatable, Sendable {
    public let tasks: [TaskWidgetItem]
    public let completionDates: [Date]
    public let focus: Focus?
    public let breakEndsAt: Date?
    var scheduledTaskStop: ResumeTaskStop?
    // Optional so a file written by an earlier version still loads after an update.
    var taskStops: [ResumeTaskStop]?
    var focusRecord: FocusRecord?
    /// Tasks completed in a widget that still have a row. `tasks` never holds them.
    var leaving: TaskWidgetLeaving?

    public struct Focus: Codable, Equatable, Sendable {
        public let taskID: UUID?
        public let title: String
        public let endsAt: Date?
        var priorityIndex: Int?
    }

    public struct QuadrantBucket: Sendable {
        public let visible: [TaskWidgetItem]
        public let total: Int
        public var overflow: Int { total - visible.count }
    }

    public static let empty = Self(tasks: [], completionDates: [], focus: nil, breakEndsAt: nil)

    public func nextTasks(at date: Date, calendar: Calendar, includingDone: Bool = false) -> [TaskWidgetItem] {
        let groups = taskGroups(at: date, calendar: calendar, includingDone: includingDone)
        return groups.main + groups.later
    }

    /// - Parameter includingDone: Whether a task that a widget completed a moment ago is still in its place. No other
    ///   row moves in that time.
    public func taskGroups(
        at date: Date, calendar: Calendar, includingDone: Bool = false
    ) -> PlanningListGroups<TaskWidgetItem> {
        if includingDone, let leaving, leaving.shows(at: date) {
            return leaving.arranged(partition(leaving.adding(to: tasks), at: date, calendar: calendar))
        }
        var ordered = tasks
        if let active = focus(at: date), let slot = active.priorityIndex, slot >= 0,
           let index = ordered.firstIndex(where: { $0.id == active.taskID }), index != slot {
            let task = ordered.remove(at: index)
            ordered.insert(task, at: min(slot, ordered.count))
        }
        return partition(ordered, at: date, calendar: calendar)
            .prioritizingResume(after: stops(at: date), calendar: calendar)
    }

    /// The visits from the newest back, with the one that ends by itself before `date`.
    private func stops(at date: Date) -> [ResumeTaskStop] {
        let stops = taskStops ?? []
        guard let scheduled = scheduledTaskStop, scheduled.endedAt <= date else { return stops }
        return stops.filter { $0.endedAt > scheduled.endedAt } + [scheduled] + stops.filter { $0.endedAt <= scheduled.endedAt }
    }

    private func partition(_ items: [TaskWidgetItem], at date: Date, calendar: Calendar) -> PlanningListGroups<TaskWidgetItem> {
        PlanningTaskGroups.partition(
            items, now: date, calendar: calendar, deadline: { $0.displayDeadline(calendar: calendar) },
            position: \.dailyOrderPosition
        )
    }

    public func recalculated(at date: Date, calendar: Calendar) -> Self {
        let evaluated = tasks.map { (evaluation: $0.evaluate(at: date, calendar: calendar), item: $0) }
        let ranked = evaluated.sorted { PlanningEngine.ranksBefore($0.evaluation, $1.evaluation) }
        return Self(
            tasks: ranked.map {
                TaskWidgetItem(evaluation: $0.evaluation, effort: $0.item.effort, checklist: $0.item.checklist)
            },
            completionDates: completionDates, focus: focus, breakEndsAt: breakEndsAt,
            scheduledTaskStop: scheduledTaskStop, taskStops: taskStops,
            focusRecord: focusRecord, leaving: leaving?.mapTasks { $0.recalculated(at: date, calendar: calendar) }
        )
    }

    /// Whether a widget that shows `stored` must load this snapshot. Time alone moves the dots and removes old
    /// records, and a widget works out both on its own.
    public func needsReload(after stored: Self?, at date: Date, calendar: Calendar) -> Bool {
        guard let stored else { return true }
        return visibleContent(at: date, calendar: calendar) != stored.visibleContent(at: date, calendar: calendar)
    }

    private func visibleContent(at date: Date, calendar: Calendar) -> Self {
        let cutoff = date.addingTimeInterval(-Self.recentInterval)
        return Self(
            tasks: tasks.map { $0.withoutTimePosition() }, completionDates: completionDates, focus: focus,
            breakEndsAt: breakEndsAt,
            scheduledTaskStop: scheduledTaskStop, taskStops: taskStops,
            focusRecord: focusRecord.map { record in
                FocusRecord(
                    sessions: record.sessions.filter { $0.endedAt > cutoff }, active: record.active,
                    activeEndsAt: record.activeEndsAt
                )
            },
            leaving: leaving?.current(at: date)?.mapTasks { $0.withoutTimePosition() }
        )
    }

    public func quadrantBuckets(at date: Date, calendar: Calendar, limit: Int) -> [EisenhowerQuadrant: QuadrantBucket] {
        Dictionary(grouping: nextTasks(at: date, calendar: calendar, includingDone: true), by: \.quadrant)
            .mapValues { QuadrantBucket(visible: Array($0.prefix(max(0, limit))), total: $0.count) }
    }

    /// The number of tasks on one side of the radar's guard line.
    public func taskCount(isUrgent: Bool) -> Int {
        tasks.count { $0.quadrant.isUrgent == isUrgent }
    }

    public func focus(at date: Date) -> Focus? {
        guard let focus, date < (focus.endsAt ?? .distantFuture) else { return nil }
        return focus
    }

    public func canStart(at date: Date) -> Bool {
        focus(at: date) == nil && date >= (breakEndsAt ?? .distantPast)
    }

    public func today(at date: Date, calendar: Calendar) -> (completed: Int, total: Int) {
        let completed = completedCount(on: date, calendar: calendar)
        let due = tasks.count { item in
            guard let deadline = item.displayDeadline(calendar: calendar) else { return false }
            return calendar.isDate(deadline, inSameDayAs: date)
        }
        return (completed, completed + due)
    }

    func completedCount(on date: Date, calendar: Calendar) -> Int {
        completionDates.count { calendar.isDate($0, inSameDayAs: date) }
    }

    public func refreshDates(after date: Date, calendar: Calendar) -> [Date] {
        guard let midnight = calendar.dateInterval(of: .day, for: date)?.end else { return [] }
        let dueDates = tasks.compactMap { item in item.isDueAllDay ? nil : item.deadline }
        let boundaries = dueDates + [focus?.endsAt, breakEndsAt].compactMap { $0 }
        let leaving = [leaving?.leavesAt].compactMap { $0 }.filter { $0 > date }
        return Array(Set(boundaries.filter { $0 > date && $0 < midnight } + leaving + [midnight])).sorted()
    }
}

extension PomodoroEngine {
    public func taskWidgetSnapshot(calendar: Calendar = .current) -> TaskWidgetSnapshot {
        let now = currentDate
        let projection = timerProjection(at: now)
        let plan = rankedPlan(at: now)
        let items = plan.map { evaluation in
            TaskWidgetItem(
                evaluation: evaluation,
                effort: effortPips(for: evaluation.task, at: now).map(\.kind),
                checklist: TaskWidgetItem.Checklist(task: evaluation.task)
            )
        }
        let focus: TaskWidgetSnapshot.Focus?
        switch projection.phase {
        case .focusing, .paused, .overrun:
            focus = activeSession.map {
                let taskID = $0.queueID == nil ? $0.taskID : nil
                return TaskWidgetSnapshot.Focus(
                    taskID: taskID, title: $0.taskTitle, endsAt: scheduledBreak.map { systemDate(for: $0.startedAt) },
                    priorityIndex: taskID.flatMap { id in planningListOrder(for: plan).firstIndex { $0.id == id } }
                )
            }
        case .ready, .breakTime, .breakOver:
            focus = nil
        }
        return TaskWidgetSnapshot(
            tasks: items, completionDates: completedTasksSortedByRecency.compactMap(\.completedAt), focus: focus,
            breakEndsAt: (projection.rest ?? scheduledBreak).map { systemDate(for: $0.endsAt) },
            scheduledTaskStop: scheduledBreak.flatMap { rest in
                guard case .task(let id) = rest.target else { return nil }
                return ResumeTaskStop(taskID: id, endedAt: systemDate(for: rest.startedAt))
            },
            taskStops: recentTaskStops(at: now, calendar: calendar),
            focusRecord: widgetFocusRecord, leaving: leavingWidgetTasks(at: now)
        )
    }

    public func startWidgetTask(_ id: UUID) {
        tick()
        guard phase == .ready || phase == .breakOver else { return }
        startMenuBarTimer(for: id)
    }
}
