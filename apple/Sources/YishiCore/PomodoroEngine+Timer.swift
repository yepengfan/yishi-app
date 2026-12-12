import Foundation

/// The exact item requested by a row, notification, or existing timer.
public enum TimerTarget: Codable, Hashable, Sendable {
    case task(UUID)
    case queueItem(queueID: UUID, itemID: UUID)

    var deepLinkURL: URL? {
        switch self {
        case .task(let id):
            URL(string: "yishi://task-timer/\(id.uuidString)")
        case .queueItem(let queueID, let itemID):
            URL(string: "yishi://queue-item-timer/\(queueID.uuidString)/\(itemID.uuidString)")
        }
    }

    public init?(deepLinkURL url: URL) {
        guard url.scheme == "yishi" else { return nil }
        let components = url.pathComponents.dropFirst()
        switch url.host {
        case "task-timer":
            guard components.count == 1, let id = UUID(uuidString: url.lastPathComponent) else { return nil }
            self = .task(id)
        case "queue-item-timer":
            guard components.count == 2, let queue = components.first, let queueID = UUID(uuidString: queue),
                  let itemID = UUID(uuidString: url.lastPathComponent) else { return nil }
            self = .queueItem(queueID: queueID, itemID: itemID)
        default:
            return nil
        }
    }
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

    public var presentedTimerTarget: TimerTarget? { activeTimerTarget ?? breakContext?.target }

    @discardableResult
    public func openTimer(for target: TimerTarget, replacingActive: Bool = false) -> TimerOpenResult {
        tick()
        if presentedTimerTarget == target { return .opened }
        guard resolveTimerTarget(target) != nil else { return .unavailable }
        if activeSession != nil {
            guard replacingActive else { return .requiresConfirmation }
            stopFocusSession()
        }
        if breakContext != nil { discardBreak() }
        timerDraft = TimerDraft(target: target, durationMinutes: settings.focusMinutes)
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
