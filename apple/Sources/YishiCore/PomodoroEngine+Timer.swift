import Foundation

/// The exact item requested by a row, notification, or existing timer.
public enum TimerTarget: Hashable, Sendable {
    case task(UUID)
    case queueItem(queueID: UUID, itemID: UUID)
}

public enum TimerOpenResult: Equatable, Sendable {
    case opened
    case requiresConfirmation
    case unavailable
}

public struct TimerDraft: Equatable, Sendable {
    public let target: TimerTarget
    public internal(set) var durationMinutes: Int
}

extension PomodoroEngine {
    public var activeTimerTarget: TimerTarget? {
        guard let activeSession else { return nil }
        if let queueID = activeSession.queueID, let itemID = activeSession.queueItemID {
            return .queueItem(queueID: queueID, itemID: itemID)
        }
        return .task(activeSession.taskID)
    }

    @discardableResult
    public func openTimer(for target: TimerTarget, replacingActive: Bool = false) -> TimerOpenResult {
        if activeTimerTarget == target { return .opened }
        guard let item = resolveTimerTarget(target) else { return .unavailable }
        if activeSession != nil {
            guard replacingActive else { return .requiresConfirmation }
            stopFocusSession()
        }
        if phase == .breakTime { skipBreak() }
        let duration: Int
        switch item {
        case .task(let task):
            let estimate = estimate(for: task)
            let remaining = task.estimatedMinutes == nil && estimate.source == .defaultPrior
                ? Double(FocusPreset.classic.minutes) : estimate.remainingMinutes
            duration = Int(min(Double(Self.maxFocusDurationMinutes), remaining).rounded(.up))
        case .queueItem:
            duration = FocusPreset.classic.minutes
        }
        timerDraft = TimerDraft(target: target, durationMinutes: Self.clampedFocusDurationMinutes(duration))
        return .opened
    }

    public func discardUnstartedTimer() {
        timerDraft = nil
    }

    func resolveTimerTarget(_ target: TimerTarget) -> FocusTarget? {
        switch target {
        case .task(let id):
            return tasks.first(where: { $0.id == id && $0.isOpenForPlanning }).map(FocusTarget.task)
        case .queueItem(let queueID, let itemID):
            guard let queue = queues.first(where: { $0.id == queueID }),
                  let item = queue.openItems.first(where: { $0.id == itemID }) else { return nil }
            return .queueItem(queue: queue, item: item)
        }
    }
}
