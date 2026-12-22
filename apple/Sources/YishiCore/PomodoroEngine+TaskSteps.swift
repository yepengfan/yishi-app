import Foundation

package struct TaskStepUndoNotice: Identifiable, Sendable {
    package let id = UUID()
    let target: TimerTarget
    let change: StepCheckChange
    package let title: String
    /// Set when checking the step also checked this ancestor because all of its children were done.
    package let autoCheckedTitle: String?
    package let checkedDescendants: Bool
    package let checkedAt: Date
}

extension PomodoroEngine {
    /// The steps of an open task or queue item.
    package func openSteps(of target: TimerTarget) -> [TaskStep]? {
        switch target {
        case .task(let id):
            return tasks.first { $0.id == id && !$0.isCompleted }?.steps
        case .queueItem(let queueID, let itemID):
            return queues.first { $0.id == queueID }?.items.first { $0.id == itemID && !$0.isCompleted }?.steps
        }
    }

    /// Returns true when this check completes the top-level steps of an open task or queue item.
    @discardableResult
    package func checkStep(_ stepID: UUID, in target: TimerTarget, offersUndo: Bool) -> Bool {
        guard var steps = openSteps(of: target), let change = steps.checkStep(stepID) else { return false }
        replaceSteps(steps, of: target)
        if offersUndo {
            pendingStepUndo = TaskStepUndoNotice(
                target: target, change: change, title: steps.step(stepID)?.title ?? "",
                autoCheckedTitle: change.autoCheckedAncestorID.flatMap { steps.step($0)?.title },
                checkedDescendants: change.checkedDescendants, checkedAt: currentDate
            )
        }
        persist()
        return steps.hasDoneAllTopLevelSteps
    }

    package func dismissTaskStepUndo(id: UUID) {
        if pendingStepUndo?.id == id { pendingStepUndo = nil }
    }

    package func undoTaskStepCheck() {
        guard let notice = pendingStepUndo else { return }
        pendingStepUndo = nil
        guard currentDate.timeIntervalSince(notice.checkedAt) < CompletedTaskUndoNotice.defaultDisplayDuration,
              var steps = openSteps(of: notice.target) else { return }
        steps.revertCheck(notice.change)
        replaceSteps(steps, of: notice.target)
        persist()
    }

    /// Completes a task or queue item after its last top-level step was checked.
    @discardableResult
    package func completeWithDoneSteps(_ target: TimerTarget) -> Bool {
        guard openSteps(of: target)?.hasDoneAllTopLevelSteps == true else { return false }
        if pendingStepUndo?.target == target { pendingStepUndo = nil }
        switch target {
        case .task(let id):
            if timerDraft?.target == target || breakContext?.target == target {
                return completeFocusedTask() != nil
            }
            return completeTask(id) != nil
        case .queueItem(let queueID, let itemID):
            if timerDraft?.target == target || breakContext?.target == target {
                _ = completeFocusedTask()
                return true
            }
            return completeQueueItem(itemID, in: queueID) != nil
        }
    }

    @discardableResult
    package func completeTaskWithDoneSteps(_ taskID: UUID) -> TaskItem? {
        guard completeWithDoneSteps(.task(taskID)) else { return nil }
        return tasks.first { $0.id == taskID }
    }

    private func replaceSteps(_ steps: [TaskStep], of target: TimerTarget) {
        switch target {
        case .task(let id):
            guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
            tasks[index].steps = steps
        case .queueItem(let queueID, let itemID):
            guard let queueIndex = queues.firstIndex(where: { $0.id == queueID }),
                  let itemIndex = queues[queueIndex].items.firstIndex(where: { $0.id == itemID }) else { return }
            queues[queueIndex].items[itemIndex].steps = steps
        }
    }
}
