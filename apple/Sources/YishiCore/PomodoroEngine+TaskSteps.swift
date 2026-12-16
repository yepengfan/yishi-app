import Foundation

package struct TaskStepUndoNotice: Identifiable, Sendable {
    package let id = UUID()
    let taskID: UUID
    let stepID: UUID
    package let title: String
    package let checkedAt: Date
}

extension PomodoroEngine {
    /// Returns true when this check completes the checklist of an open task.
    @discardableResult
    package func checkTaskStep(_ stepID: UUID, in taskID: UUID, offersUndo: Bool) -> Bool {
        guard let taskIndex = tasks.firstIndex(where: { $0.id == taskID && !$0.isCompleted }),
              let stepIndex = tasks[taskIndex].steps.firstIndex(where: { $0.id == stepID && !$0.isDone })
        else { return false }
        tasks[taskIndex].steps[stepIndex].isDone = true
        if offersUndo {
            pendingStepUndo = TaskStepUndoNotice(
                taskID: taskID, stepID: stepID, title: tasks[taskIndex].steps[stepIndex].title, checkedAt: currentDate
            )
        }
        persist()
        return tasks[taskIndex].hasDoneAllSteps
    }

    package func dismissTaskStepUndo(id: UUID) {
        if pendingStepUndo?.id == id { pendingStepUndo = nil }
    }

    package func undoTaskStepCheck() {
        guard let notice = pendingStepUndo else { return }
        pendingStepUndo = nil
        guard currentDate.timeIntervalSince(notice.checkedAt) < CompletedTaskUndoNotice.defaultDisplayDuration,
              let taskIndex = tasks.firstIndex(where: { $0.id == notice.taskID && !$0.isCompleted }),
              let stepIndex = tasks[taskIndex].steps.firstIndex(where: { $0.id == notice.stepID && $0.isDone })
        else { return }
        tasks[taskIndex].steps[stepIndex].isDone = false
        persist()
    }

    @discardableResult
    package func completeTaskWithDoneSteps(_ taskID: UUID) -> TaskItem? {
        guard tasks.first(where: { $0.id == taskID })?.hasDoneAllSteps == true else { return nil }
        if pendingStepUndo?.taskID == taskID { pendingStepUndo = nil }
        if timerDraft?.target == .task(taskID) || breakContext?.target == .task(taskID) {
            return completeFocusedTask()
        }
        return completeTask(taskID)
    }
}
