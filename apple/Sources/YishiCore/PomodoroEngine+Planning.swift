import Foundation

/// Planning evaluation, radar inspection, and task planning mutations for `PomodoroEngine`.
extension PomodoroEngine {
    public func estimate(for task: TaskItem) -> DurationEstimate {
        DurationEstimator.estimate(for: task, allTasks: tasks, sessions: sessions)
    }

    public func rankedPlan(
        at now: Date? = nil,
        dailyFocusCapacityHours: Double = PlanningEngine.defaultDailyFocusCapacityHours,
        axisDirection: RadarXAxisDirection = PlanningEngine.defaultXAxisDirection
    ) -> [PlannedTaskEvaluation] {
        PlanningEngine.evaluate(
            tasks: tasks,
            sessions: sessions,
            now: now ?? currentDate,
            dailyFocusCapacityHours: dailyFocusCapacityHours,
            axisDirection: axisDirection
        )
    }

    public func nextTaskEvaluation(
        at now: Date? = nil,
        dailyFocusCapacityHours: Double = PlanningEngine.defaultDailyFocusCapacityHours,
        axisDirection: RadarXAxisDirection = PlanningEngine.defaultXAxisDirection
    ) -> PlannedTaskEvaluation? {
        rankedPlan(
            at: now,
            dailyFocusCapacityHours: dailyFocusCapacityHours,
            axisDirection: axisDirection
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
                ?? taskID
        }
        persist()
    }

    public func launchFocus(on taskID: UUID) {
        guard tasks.contains(where: { $0.id == taskID }) else { return }
        selectTask(taskID)
        tick(at: currentDate)
        if phase == .ready || phase == .breakTime {
            startFocus()
        } else if phase == .paused {
            resumeFocus()
        }
    }
}
