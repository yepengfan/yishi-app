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
    func prepareNextBlock(after rest: BreakContext) {
        discardBreak()
        if let target = rest.target, resolveTimerTarget(target) != nil {
            timerDraft = TimerDraft(target: target, durationMinutes: settings.focusMinutes)
        }
    }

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
            clearPlanningInspection()
        }
        if breakContext != nil {
            discardBreak()
            persist()
        }
        timerDraft = TimerDraft(target: target, durationMinutes: settings.focusMinutes)
        return .opened
    }

    /// Starts with the length its dial would show. Another running or paused timer needs a confirmation first.
    @discardableResult
    public func startTimer(for target: TimerTarget, replacingActive: Bool = false) -> TimerOpenResult {
        let result = openTimer(for: target, replacingActive: replacingActive)
        if result == .opened { startFocus() }
        return result
    }

    public func title(for target: TimerTarget) -> String? { resolveTimerTarget(target)?.title }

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

    public func skipBreak() {
        let now = currentDate
        tick(at: now)
        guard phase == .breakTime else { return }
        timerAlertsAcknowledgedThrough = now
        finishBreak(at: now)
    }

    func finishBreak(at date: Date) {
        if let rest = breakContext {
            mindfulBreakRecorder?.finish(rest, at: date)
            breakContext = rest.ended(at: date)
        }
        phase = .breakOver
        persist()
    }

    func discardBreak() {
        if phase == .breakTime, let rest = breakContext {
            mindfulBreakRecorder?.finish(rest, at: currentDate)
        }
        breakContext = nil
        phase = .ready
    }

    @discardableResult
    func discardUnavailableBreak() -> Bool {
        guard let target = breakContext?.target, resolveTimerTarget(target) == nil else { return false }
        discardBreak()
        return true
    }

    func restoreTimer(from timer: StoredFocusTimer?) {
        switch timer {
        case .active(let active, let phase, let settings):
            activeSession = active
            self.phase = phase
            runningSettings = settings
        case .rest(let rest, let phase):
            breakContext = rest
            self.phase = phase
        case nil:
            break
        }
    }
}
