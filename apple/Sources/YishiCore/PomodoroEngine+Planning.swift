import Foundation

/// Planning evaluation, radar inspection, and task planning mutations for `PomodoroEngine`.
extension PomodoroEngine {
    public func estimate(for task: TaskItem) -> DurationEstimate {
        DurationEstimator.estimate(for: task, allTasks: tasks, sessions: sessions)
    }

    public func rankedPlan(
        at now: Date? = nil,
        dailyFocusCapacityHours: Double = PlanningEngine.defaultDailyFocusCapacityHours
    ) -> [PlannedTaskEvaluation] {
        PlanningEngine.evaluate(
            tasks: tasks,
            sessions: sessions,
            now: now ?? currentDate,
            dailyFocusCapacityHours: dailyFocusCapacityHours
        )
    }

    public func nextTaskEvaluation(
        at now: Date? = nil,
        dailyFocusCapacityHours: Double = PlanningEngine.defaultDailyFocusCapacityHours
    ) -> PlannedTaskEvaluation? {
        rankedPlan(
            at: now,
            dailyFocusCapacityHours: dailyFocusCapacityHours
        ).first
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
        userOverrideMinutes: Int? = nil,
        select: Bool = true
    ) -> TaskItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let task = TaskItem(
            title: trimmed,
            estimatedPomodoros: estimatedPomodoros,
            importanceScore: importanceScore,
            deadline: deadline,
            userOverrideMinutes: userOverrideMinutes,
            isCompleted: false,
            createdAt: currentDate
        )
        tasks.insert(task, at: 0)
        if select || selectedTaskID == nil {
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
        userOverrideMinutes: Int?
    ) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        tasks[index].title = trimmed
        tasks[index].importanceScore = TaskItem.clampedImportance(importanceScore)
        tasks[index].deadline = deadline
        tasks[index].userOverrideMinutes = userOverrideMinutes.flatMap { $0 > 0 ? $0 : nil }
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

    public func completeTask(_ taskID: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        guard !tasks[index].isCompleted else { return }
        tasks[index].isCompleted = true
        tasks[index].completedAt = currentDate
        if inspectedTaskID == taskID {
            inspectedTaskID = nil
        }
        if selectedTaskID == taskID && activeSession == nil {
            selectedTaskID = nextTaskEvaluation()?.task.id
                ?? tasks.first(where: { !$0.isCompleted })?.id
        }
        persist()
    }

    public func toggleTaskCompletion(_ taskID: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        tasks[index].isCompleted.toggle()
        tasks[index].completedAt = tasks[index].isCompleted ? currentDate : nil

        if tasks[index].isCompleted {
            if inspectedTaskID == taskID {
                inspectedTaskID = nil
            }
            if selectedTaskID == taskID && activeSession == nil {
                selectedTaskID = nextTaskEvaluation()?.task.id
                    ?? tasks.first(where: { !$0.isCompleted })?.id
            }
        }
        persist()
    }

    public func deleteTask(_ taskID: UUID) {
        guard activeSession?.taskID != taskID else { return }
        tasks.removeAll { $0.id == taskID }
        if inspectedTaskID == taskID {
            inspectedTaskID = nil
        }
        if selectedTaskID == taskID {
            selectedTaskID = nextTaskEvaluation()?.task.id
                ?? tasks.first(where: { !$0.isCompleted })?.id
        }
        persist()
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

        selectTask(target.id)
        startFocus()
    }

    /// Stops the active Pomodoro session, records its elapsed focus time without completing the task,
    /// and highlights that task for seamless return to the Planning tab.
    @discardableResult
    public func stopFocusSession() -> FocusSession? {
        guard let active = activeSession else { return nil }
        let focusedTaskID = active.taskID
        let elapsed = active.elapsedActiveSeconds(at: currentDate)
        let outcome: SessionOutcome = elapsed >= active.plannedSeconds ? .completed : .interrupted
        let recorded = finishSession(
            outcome: outcome,
            markTaskCompleted: false,
            startBreak: false
        )
        inspectPlanningTask(focusedTaskID)
        return recorded
    }

    /// Completes the currently focused (or selected) task directly from Focus: finishes and records
    /// any active Pomodoro session first, marks the task done, advances `selectedTaskID` to the new
    /// `Next #1`, and clears planning inspection so Planning opens cleanly at the top.
    @discardableResult
    public func completeFocusedTask() -> TaskItem? {
        if let active = activeSession {
            let targetID = active.taskID
            _ = finishSession(outcome: .completed, markTaskCompleted: true, startBreak: false)
            clearPlanningInspection()
            return tasks.first(where: { $0.id == targetID })
        }

        guard let targetID = selectedTaskID,
              let target = tasks.first(where: { $0.id == targetID && !$0.isCompleted }) else {
            return nil
        }
        completeTask(target.id)
        clearPlanningInspection()
        return tasks.first(where: { $0.id == targetID })
    }
}
