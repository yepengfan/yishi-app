import Foundation

public struct TaskWidgetItem: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let deadline: Date?
    public let isDueAllDay: Bool
    public let quadrant: EisenhowerQuadrant
    public let radarX: Double
    public let radarY: Double
    public let effort: [EffortPip.Kind]
    public let checklist: Checklist?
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

    init(evaluation: PlannedTaskEvaluation, effort: [EffortPip.Kind], checklist: Checklist?) {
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
        dailyOrderPosition = task.dailyOrderPosition
        createdAt = task.createdAt
        importance = task.importanceScore
        estimate = evaluation.estimate
    }

    func evaluate(at date: Date, calendar: Calendar) -> PlannedTaskEvaluation {
        var task = TaskItem(
            id: id, title: title, importanceScore: importance, deadline: deadline, isDueAllDay: isDueAllDay,
            createdAt: createdAt
        )
        task.dailyOrderPosition = dailyOrderPosition
        return PlanningEngine.evaluateSingle(task: task, estimate: estimate, now: date, calendar: calendar)
    }

    public func displayDeadline(calendar: Calendar) -> Date? {
        guard let deadline, isDueAllDay else { return deadline }
        return TaskItem.localDate(forEncodedAllDay: deadline, calendar: calendar)
    }

    public func isOverdue(at date: Date, calendar: Calendar) -> Bool {
        guard let deadline = displayDeadline(calendar: calendar) else { return false }
        return isDueAllDay ? calendar.startOfDay(for: deadline) < calendar.startOfDay(for: date) : deadline <= date
    }

    func guardRailStarts(after date: Date, before midnight: Date, calendar: Calendar) -> Date? {
        guard let due = displayDeadline(calendar: calendar), calendar.isDate(due, inSameDayAs: date),
              !evaluate(at: date, calendar: calendar).isUrgent else { return nil }
        var calm = date
        var urgent = isDueAllDay ? midnight.addingTimeInterval(-1) : due
        guard urgent > calm, evaluate(at: urgent, calendar: calendar).isUrgent else { return nil }
        // With a fixed estimate, declining runway crosses the guard rail only once.
        while urgent.timeIntervalSince(calm) > 1 {
            let midpoint = calm.addingTimeInterval(urgent.timeIntervalSince(calm) / 2)
            if evaluate(at: midpoint, calendar: calendar).isUrgent { urgent = midpoint } else { calm = midpoint }
        }
        return urgent
    }
}

public struct TaskWidgetSnapshot: Codable, Equatable, Sendable {
    public let tasks: [TaskWidgetItem]
    public let completionDates: [Date]
    public let focus: Focus?
    public let breakEndsAt: Date?
    var lastTaskStop: ResumeTaskStop?
    var scheduledTaskStop: ResumeTaskStop?
    // Optional so a file written by an earlier version still loads after an update.
    var focusRecord: FocusRecord?
    var recentlyDone: [DoneTask]?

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

    public func nextTasks(at date: Date, calendar: Calendar) -> [TaskWidgetItem] {
        let groups = taskGroups(at: date, calendar: calendar)
        return groups.main + groups.later
    }

    public func taskGroups(at date: Date, calendar: Calendar) -> PlanningListGroups<TaskWidgetItem> {
        let nextStop = scheduledTaskStop.flatMap { stop in
            stop.endedAt <= date && stop.endedAt >= (lastTaskStop?.endedAt ?? .distantPast) ? stop : nil
        } ?? lastTaskStop
        var ordered = tasks
        if let active = focus(at: date), let slot = active.priorityIndex, slot >= 0,
           let index = ordered.firstIndex(where: { $0.id == active.taskID }), index != slot {
            let task = ordered.remove(at: index)
            ordered.insert(task, at: min(slot, ordered.count))
        }
        return partition(ordered, at: date, calendar: calendar)
            .prioritizingResume(nextStop?.taskID(on: date, calendar: calendar)) {
                $0.evaluate(at: date, calendar: calendar).isUrgent
            }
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
            lastTaskStop: lastTaskStop, scheduledTaskStop: scheduledTaskStop,
            focusRecord: focusRecord, recentlyDone: recentlyDone
        )
    }

    public func quadrantBuckets(at date: Date, calendar: Calendar, limit: Int) -> [EisenhowerQuadrant: QuadrantBucket] {
        Dictionary(grouping: nextTasks(at: date, calendar: calendar), by: \.quadrant)
            .mapValues { QuadrantBucket(visible: Array($0.prefix(max(0, limit))), total: $0.count) }
    }

    public func focus(at date: Date) -> Focus? {
        guard let focus, date < (focus.endsAt ?? .distantFuture) else { return nil }
        return focus
    }

    public func canStart(at date: Date) -> Bool {
        focus(at: date) == nil && date >= (breakEndsAt ?? .distantPast)
    }

    public func today(at date: Date, calendar: Calendar) -> (completed: Int, total: Int) {
        let completed = completionDates.count { calendar.isDate($0, inSameDayAs: date) }
        let due = tasks.count { item in
            guard let deadline = item.displayDeadline(calendar: calendar) else { return false }
            return calendar.isDate(deadline, inSameDayAs: date)
        }
        return (completed, completed + due)
    }

    public func refreshDates(after date: Date, calendar: Calendar) -> [Date] {
        guard let midnight = calendar.dateInterval(of: .day, for: date)?.end else { return [] }
        let dueDates = tasks.compactMap { item in item.isDueAllDay ? nil : item.deadline }
        let resumeToday = lastTaskStop?.taskID(on: date, calendar: calendar) != nil
            || scheduledTaskStop.map { calendar.isDate($0.endedAt, inSameDayAs: date) } == true
        let urgencyChanges = resumeToday ? tasks.compactMap {
            $0.guardRailStarts(after: date, before: midnight, calendar: calendar)
        } : []
        let boundaries = dueDates + urgencyChanges + [focus?.endsAt, breakEndsAt].compactMap { $0 }
        return Array(Set(boundaries.filter { $0 > date && $0 < midnight } + [midnight])).sorted()
    }
}

extension PomodoroEngine {
    public func taskWidgetSnapshot() -> TaskWidgetSnapshot {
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
            lastTaskStop: ResumeTaskStop(sessions: sessions, excluding: activeSession?.sessionID, at: now),
            scheduledTaskStop: scheduledBreak.flatMap { rest in
                guard case .task(let id) = rest.target else { return nil }
                return ResumeTaskStop(taskID: id, endedAt: systemDate(for: rest.startedAt))
            },
            focusRecord: widgetFocusRecord, recentlyDone: widgetRecentlyDone
        )
    }

    public func startWidgetTask(_ id: UUID) {
        tick()
        guard phase == .ready || phase == .breakOver else { return }
        startMenuBarTimer(for: id)
    }

    public func completeWidgetTask(_ id: UUID, displayedStepID: UUID? = nil) {
        tick()
        guard let task = tasks.first(where: { $0.id == id && $0.isOpenForPlanning }),
              task.nextStep?.id == displayedStepID else { return }
        if let displayedStepID {
            checkStep(displayedStepID, in: .task(id), offersUndo: false)
            return
        }
        let completed = task.hasDoneAllSteps ? completeTaskWithDoneSteps(id) : completeTask(id)
        guard completed != nil, let undo = pendingUndoCompletion, undo.taskID == id else { return }
        dismissPendingUndoCompletion(id: undo.id)
    }
}
