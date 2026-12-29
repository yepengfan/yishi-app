import Foundation

/// Planning evaluation, radar inspection, and task planning mutations for `PomodoroEngine`.
extension PomodoroEngine {
    /// The history is read once after each change of the tasks or sessions.
    var planningHistory: PlanningHistory {
        // Read both also when the history is stored, so that every view that uses it observes them.
        let tasks = tasks, sessions = sessions
        if let storedPlanningHistory { return storedPlanningHistory }
        let history = PlanningHistory(tasks: tasks, sessions: sessions)
        storedPlanningHistory = history
        return history
    }

    public func estimate(for task: TaskItem) -> DurationEstimate {
        planningHistory.estimate(for: task)
    }

    public func rankedPlan(
        at now: Date? = nil,
        dailyFocusCapacityHours: Double = PlanningEngine.defaultDailyFocusCapacityHours
    ) -> [PlannedTaskEvaluation] {
        PlanningEngine.evaluate(
            tasks: tasks,
            history: planningHistory,
            now: now ?? currentDate,
            dailyFocusCapacityHours: dailyFocusCapacityHours
        )
    }

    /// The first task in the Tasks list, which carries the Next #1 mark.
    public func nextTaskEvaluation(at now: Date? = nil, calendar: Calendar = .current) -> PlannedTaskEvaluation? {
        let now = now ?? currentDate
        let plan = rankedPlan(at: now)
        let groups = planningTaskGroups(for: plan, at: now, calendar: calendar)
        let nextID = (groups.main.first ?? groups.later.first)?.id
        return plan.first { $0.id == nextID }
    }

    public func planningTaskGroups(
        for plan: [PlannedTaskEvaluation], at now: Date, calendar: Calendar
    ) -> PlanningTaskGroups {
        let stop = ResumeTaskStop(sessions: sessions, excluding: activeSession?.sessionID, at: now, calendar: calendar)
        return PlanningTaskGroups(
            tasks: planningListOrder(for: plan), now: now, calendar: calendar,
            resumeTaskID: stop?.taskID(on: now, calendar: calendar)
        )
    }

    /// Preserve the timed task's slot when a completed block changes its remaining estimate.
    public func planningListOrder(for plan: [PlannedTaskEvaluation]) -> [TaskItem] {
        var ordered = plan.map(\.task)
        guard case .task(let id) = presentedTimerTarget,
              let currentIndex = ordered.firstIndex(where: { $0.id == id }),
              let startedAt = activeSession?.startedAt ?? sessions.first(where: { $0.id == breakContext?.sessionID })?.startedAt
        else { return ordered }

        let originalPlan = PlanningEngine.evaluate(
            tasks: tasks, sessions: sessions.filter { $0.endedAt <= startedAt }, now: startedAt
        )
        if let originalIndex = originalPlan.firstIndex(where: { $0.id == id }), originalIndex != currentIndex {
            let runningTask = ordered.remove(at: currentIndex)
            ordered.insert(runningTask, at: min(originalIndex, ordered.count))
        }
        return ordered
    }

    public var completedTasksSortedByRecency: [TaskItem] {
        tasks
            .filter { $0.isCompleted || $0.completedAt != nil }
            .sorted { lhs, rhs in
                let lhsDate = lhs.completedAt ?? lhs.createdAt
                let rhsDate = rhs.completedAt ?? rhs.createdAt
                if lhsDate != rhsDate {
                    return lhsDate > rhsDate
                }
                if lhs.createdAt != rhs.createdAt {
                    return lhs.createdAt > rhs.createdAt
                }
                return lhs.id.uuidString < rhs.id.uuidString
            }
    }

    public func inspectPlanningTask(_ taskID: UUID?) {
        guard let taskID else {
            inspectedTaskID = nil
            return
        }
        guard tasks.contains(where: { $0.id == taskID && !$0.isCompleted && $0.completedAt == nil }) else {
            inspectedTaskID = nil
            return
        }
        inspectedTaskID = taskID
    }

    public func toggleRadarTaskInspection(_ taskID: UUID) {
        if inspectedTaskID == taskID {
            inspectedTaskID = nil
        } else {
            inspectPlanningTask(taskID)
        }
    }

    public func clearPlanningInspection() {
        inspectedTaskID = nil
    }

    @discardableResult
    public func addTask(
        title: String,
        estimatedPomodoros: Int? = nil,
        importanceScore: Double = TaskImportancePreset.important.score,
        deadline: Date? = nil,
        isDueAllDay: Bool = false,
        reminder: TaskReminder? = nil,
        userOverrideMinutes: Int? = nil,
        select: Bool = true,
        notes: String? = nil,
        repeatRule: TaskRepeatRule? = nil,
        calendar: Calendar = .current,
        steps: [TaskStep] = []
    ) -> TaskItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var task = TaskItem(
            title: trimmed,
            estimatedPomodoros: estimatedPomodoros,
            importanceScore: importanceScore,
            deadline: deadline,
            isDueAllDay: isDueAllDay,
            reminder: reminder,
            userOverrideMinutes: userOverrideMinutes,
            isCompleted: false,
            createdAt: currentDate,
            notes: notes.flatMap { $0.isEmpty ? nil : $0 },
            steps: steps
        )
        setRecurrence(on: &task, rule: repeatRule, calendar: calendar)
        tasks.insert(task, at: 0)
        if activeSession == nil && timerDraft == nil && (select || selectedTaskID == nil) {
            selectTask(task.id)
        } else {
            persist()
        }
        return task
    }

    public func updateTask(
        _ taskID: UUID,
        title: String,
        importanceScore: Double,
        deadline: Date?,
        userOverrideMinutes: Int?,
        isDueAllDay: Bool = false,
        reminder: TaskReminder? = nil,
        notes: String? = nil,
        repeatRule: TaskRepeatRule? = nil,
        calendar: Calendar = .current,
        steps: [TaskStep]? = nil
    ) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        var task = tasks[index]
        task.title = trimmed
        task.importanceScore = TaskItem.clampedImportance(importanceScore)
        task.deadline = deadline
        task.isDueAllDay = deadline != nil && isDueAllDay
        task.reminder = deadline == nil ? nil : reminder
        task.userOverrideMinutes = userOverrideMinutes.flatMap { $0 > 0 ? $0 : nil }
        task.notes = notes.flatMap { $0.isEmpty ? nil : $0 }
        if let steps { task.steps = steps.attachedSteps() }
        setRecurrence(on: &task, rule: repeatRule, calendar: calendar, previous: tasks[index])
        tasks[index] = task
        if var active = activeSession, active.taskID == taskID {
            active.taskTitle = trimmed
            activeSession = active
        }
        persist()
    }

    public func updateImportance(for taskID: UUID, importanceScore: Double) {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        tasks[index].importanceScore = TaskItem.clampedImportance(importanceScore)
        persist()
    }

    public func setUserOverrideMinutes(for taskID: UUID, minutes: Int?) {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        tasks[index].userOverrideMinutes = minutes.flatMap { $0 > 0 ? $0 : nil }
        persist()
    }

    /// Completes a task from its reminder. The app can be suspended since a block ended, so the timer comes first.
    package func completeReminderTask(_ taskID: UUID) {
        tick()
        _ = completeTask(taskID)
    }

    @discardableResult
    public func completeTask(_ taskID: UUID) -> TaskItem? {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }) else { return nil }
        guard !tasks[index].isCompleted else { return nil }
        if activeSession?.taskID == taskID, activeSession?.queueID == nil {
            _ = finishSession(outcome: .completed, markTaskCompleted: true, startBreak: false)
            return tasks[index]
        }
        let completedAt = currentDate
        if breakContext?.target == .task(taskID) { timerAlertsAcknowledgedThrough = completedAt }
        recordTaskCompletion(at: index, completedAt: completedAt)
        let completed = tasks[index]
        if inspectedTaskID == taskID {
            inspectedTaskID = nil
        }
        if selectedTaskID == taskID && activeSession == nil {
            selectedTaskID = nextTaskEvaluation()?.task.id
                ?? tasks.first(where: { !$0.isCompleted })?.id
        }
        discardUnavailableBreak()
        persist()
        return completed
    }

    /// Restores a completed task back to the active radar and Next ranking while keeping its logged focus history.
    @discardableResult
    public func restoreTask(_ taskID: UUID) -> TaskItem? {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }) else { return nil }
        guard tasks[index].isCompleted || tasks[index].completedAt != nil else { return nil }
        tasks[index].isCompleted = false
        tasks[index].completedAt = nil
        tasks[index].recurrence = nil
        tasks[index].recurrenceSeriesID = nil
        tasks[index].recurrencePredecessorID = nil
        let restored = tasks[index]
        if selectedTaskID == nil {
            selectedTaskID = restored.id
        }
        if pendingUndoCompletion?.taskID == taskID {
            pendingUndoCompletion = nil
        }
        persist()
        return restored
    }

    public func activeUndoCompletion(at now: Date? = nil) -> CompletedTaskUndoNotice? {
        guard let notice = pendingUndoCompletion else { return nil }
        return notice.isExpired(at: now ?? currentDate) ? nil : notice
    }

    public func purgeExpiredUndoCompletion(at now: Date? = nil) {
        guard let notice = pendingUndoCompletion else { return }
        if notice.isExpired(at: now ?? currentDate) {
            pendingUndoCompletion = nil
        }
    }

    public func dismissPendingUndoCompletion(id: UUID? = nil) {
        guard let current = pendingUndoCompletion else { return }
        if id == nil || current.id == id {
            pendingUndoCompletion = nil
        }
    }

    public func toggleTaskCompletion(_ taskID: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        if tasks[index].isCompleted {
            _ = restoreTask(taskID)
        } else {
            _ = completeTask(taskID)
        }
    }

    public func launchFocus(on taskID: UUID) {
        guard let target = tasks.first(where: { $0.id == taskID && !$0.isCompleted }) else { return }
        tick(at: currentDate)

        if let active = activeSession {
            if active.taskID == target.id {
                if phase == .paused {
                    resumeFocus()
                }
                return
            }
            let elapsed = active.elapsedActiveSeconds(at: currentDate)
            let outcome: SessionOutcome = elapsed >= active.plannedSeconds ? .completed : .interrupted
            _ = finishSession(outcome: outcome, markTaskCompleted: false, startBreak: false)
        }

        if breakContext != nil { discardBreak() }
        selectTask(target.id)
        startFocus()
    }

    /// Stops the active Pomodoro session, records its elapsed focus time without completing the task,
    /// and highlights that task for seamless return to the Planning tab.
    @discardableResult
    public func stopFocusSession() -> FocusSession? {
        guard let active = activeSession else { return nil }
        let focusedTaskID = active.taskID
        let isQueueSession = active.queueID != nil
        let elapsed = active.elapsedActiveSeconds(at: currentDate)
        let outcome: SessionOutcome = elapsed >= active.plannedSeconds ? .completed : .interrupted
        let recorded = finishSession(
            outcome: outcome,
            markTaskCompleted: false,
            startBreak: false
        )
        if !isQueueSession {
            inspectPlanningTask(focusedTaskID)
        }
        return recorded
    }

    /// Completes the currently focused (or selected) task directly from Focus: finishes and records
    /// any active Pomodoro session first, marks the task done, advances `selectedTaskID` to the new
    /// `Next #1`, and clears planning inspection so Planning opens cleanly at the top.
    @discardableResult
    public func completeFocusedTask() -> TaskItem? {
        tick()
        if let target = timerDraft?.target ?? breakContext?.target {
            discardUnstartedTimer()
            if breakContext?.target == target { timerAlertsAcknowledgedThrough = currentDate }
            if breakContext != nil { discardBreak() }
            return completeTimerTarget(target)
        }
        if let active = activeSession {
            if active.queueID != nil {
                _ = finishSession(outcome: .completed, markTaskCompleted: true, startBreak: false)
                return nil
            }
            let targetID = active.taskID
            _ = finishSession(outcome: .completed, markTaskCompleted: true, startBreak: false)
            clearPlanningInspection()
            return tasks.first(where: { $0.id == targetID })
        }

        if let qID = selectedQueueID,
           let queue = queues.first(where: { $0.id == qID }) {
            let resolvedItemID = selectedQueueItemID
                .flatMap { id in queue.items.first(where: { $0.id == id && !$0.isCompleted })?.id }
                ?? queue.headItem?.id
            if let resolvedItemID {
                _ = completeQueueItem(resolvedItemID, in: qID)
            }
            return nil
        }

        guard let targetID = selectedTaskID,
              let target = tasks.first(where: { $0.id == targetID && !$0.isCompleted }) else {
            return nil
        }
        completeTask(target.id)
        clearPlanningInspection()
        return tasks.first(where: { $0.id == targetID })
    }

    private func completeTimerTarget(_ target: TimerTarget) -> TaskItem? {
        switch target {
        case .task(let id):
            return completeTask(id)
        case .queueItem(let queueID, let itemID):
            _ = completeQueueItem(itemID, in: queueID)
            return nil
        }
    }
}

/// Task effort projection helpers on `PomodoroEngine`.
extension PomodoroEngine {
    public func completedPomodoroCount(for taskID: UUID) -> Int {
        sessions.reduce(into: 0) { count, session in
            if session.taskID == taskID && session.outcome == .completed {
                count += 1
            }
        }
    }

    public func actualMinutes(for taskID: UUID, includingActiveAt now: Date? = nil) -> Double {
        let recordedSeconds = sessions.reduce(into: 0.0) { total, session in
            if session.taskID == taskID {
                total += session.actualSeconds
            }
        }
        let activeSeconds: TimeInterval
        if let now, let activeSession, activeSession.taskID == taskID {
            activeSeconds = activeSession.elapsedActiveSeconds(at: now)
        } else {
            activeSeconds = 0
        }
        return (recordedSeconds + activeSeconds) / 60.0
    }

    public func effortPips(
        for task: TaskItem, at now: Date? = nil, includingInterruptedSessions: Bool = true
    ) -> [EffortPip] {
        let reference = now ?? currentDate
        let projection = timerProjection(at: reference)
        let finished = finishedEffort(for: task.id, in: projection)
        let phaseNow = projection.phase
        let activeFill = activeSession.flatMap { active -> Double? in
            guard active.taskID == task.id,
                  phaseNow == .focusing || phaseNow == .paused || phaseNow == .overrun,
                  !sessions.contains(where: { $0.id == active.sessionID }) else { return nil }
            let elapsed = active.elapsedActiveSeconds(at: reference)
            return min(1, elapsed / max(1, active.plannedSeconds))
        }

        return EffortPip.project(
            finished: includingInterruptedSessions ? finished : finished.filter { $0 == .completed },
            isActive: activeFill != nil,
            estimated: estimatedEffortPipCount(for: task),
            activeFillFraction: activeFill
        )
    }

    func estimatedEffortPipCount(for task: TaskItem) -> Int {
        let activeMinutes = estimate(for: task).activeEstimateMinutes
        return max(
            1,
            Int((Double(activeMinutes) / Double(TaskItem.standardPomodoroMinutes)).rounded())
        )
    }

    /// Completed blocks and interruptions of at least one minute, in the order they happened.
    /// Includes an automatic block that ended before the app could record it.
    func finishedEffort(for taskID: UUID, in projection: FocusTimerProjection) -> [EffortPip.Kind] {
        var history = planningHistory.sessions(for: taskID)
        if let pending = projection.elapsedAutomaticBlock, let rest = projection.rest, pending.taskID == taskID,
           !history.contains(where: { $0.id == pending.sessionID }) {
            history.append(pending.recorded(endingAt: rest.startedAt, outcome: .completed))
        }
        return EffortPip.inOrder(history.compactMap { session in
            let kind: EffortPip.Kind
            switch session.outcome {
            case .completed: kind = .completed
            case .interrupted where session.actualSeconds >= 60: kind = .partial(actualSeconds: session.actualSeconds)
            case .interrupted: return nil
            }
            return .init(id: session.id, startedAt: session.startedAt, endedAt: session.endedAt, kind: kind)
        })
    }
}
