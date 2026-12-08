import Foundation

/// Pure domain snapshot representing an active Pomodoro Live Activity state.
public struct FocusLiveActivitySnapshot: Codable, Hashable, Sendable {
    public enum Mode: String, Codable, Hashable, Sendable {
        case focusing
        case paused
        case overrun
    }

    public static let deepLinkURL: URL? = URL(string: "yishi://focus")

    public let sessionID: UUID
    public let taskTitle: String
    public let mode: Mode
    /// Effective start of the planned focus interval (adjusted for pauses).
    public let startedAt: Date
    /// Effective end of the planned focus interval (countdown end in `.focusing`, count-up anchor in `.overrun`).
    public let plannedEndAt: Date
    /// Remaining countdown seconds when paused before planned end; `nil` otherwise.
    public let pausedRemainingSeconds: TimeInterval?
    /// Elapsed overrun seconds when paused during flow overrun; `nil` otherwise.
    public let pausedOverrunSeconds: TimeInterval?
    public let completedPomodoros: Int
    public let estimatedPomodoros: Int?

    public init(
        sessionID: UUID,
        taskTitle: String,
        mode: Mode,
        startedAt: Date,
        plannedEndAt: Date,
        pausedRemainingSeconds: TimeInterval? = nil,
        pausedOverrunSeconds: TimeInterval? = nil,
        completedPomodoros: Int,
        estimatedPomodoros: Int?
    ) {
        self.sessionID = sessionID
        self.taskTitle = taskTitle
        self.mode = mode
        self.startedAt = startedAt
        self.plannedEndAt = plannedEndAt
        self.pausedRemainingSeconds = pausedRemainingSeconds.map { max(0, $0) }
        self.pausedOverrunSeconds = pausedOverrunSeconds.map { max(0, $0) }
        self.completedPomodoros = max(0, completedPomodoros)
        self.estimatedPomodoros = estimatedPomodoros.flatMap { $0 > 0 ? $0 : nil }
    }

    /// Planned focus block duration in seconds.
    public var plannedDuration: TimeInterval {
        max(1, plannedEndAt.timeIntervalSince(startedAt))
    }

    /// End timestamp of the first overrun lap (matching one planned Pomodoro duration).
    public var overrunLapEndAt: Date {
        plannedEndAt.addingTimeInterval(plannedDuration)
    }

    /// True when paused after the planned focus duration has already completed.
    public var isPausedInOverrun: Bool {
        mode == .paused && pausedOverrunSeconds != nil
    }

    /// Effective mode accounting for ActivityKit staleness once `plannedEndAt` passes while backgrounded.
    public func effectiveMode(isStale: Bool) -> Mode {
        if mode == .focusing && isStale {
            return .overrun
        }
        return mode
    }

    /// True when the Live Activity should use flow overrun visual styling (`YishiPalette.overrun`).
    public func isOverrunStyle(isStale: Bool = false) -> Bool {
        effectiveMode(isStale: isStale) == .overrun || isPausedInOverrun
    }

    /// Formatted static time string used while paused (never includes a `+` prefix).
    public var formattedPausedTime: String {
        if let pausedOverrunSeconds {
            return TimerFormatter.formatOverrun(overrunSeconds: pausedOverrunSeconds)
        }
        if let pausedRemainingSeconds {
            return TimerFormatter.formatCountdown(remainingSeconds: pausedRemainingSeconds)
        }
        return TimerFormatter.formatCountdown(remainingSeconds: 0)
    }

    /// Progress fraction (`0.0...1.0`) for static paused ring/bar rendering.
    public var pausedProgress: Double {
        if let pausedOverrunSeconds {
            return min(1.0, max(0.0, pausedOverrunSeconds / plannedDuration))
        }
        if let pausedRemainingSeconds {
            return min(1.0, max(0.0, pausedRemainingSeconds / plannedDuration))
        }
        return 0.0
    }

    /// Non-nil timestamp when the app should automatically tick from `.focusing` to `.overrun`.
    public var autoTransitionDate: Date? {
        mode == .focusing ? plannedEndAt : nil
    }

    /// Ordered effort pips for the active task (`completed`, 1 `active`, then `remaining`).
    public var effortPips: [EffortPip] {
        var pips: [EffortPip] = []
        var nextID = 0

        for _ in 0..<completedPomodoros {
            pips.append(EffortPip(id: nextID, kind: .completed))
            nextID += 1
        }

        pips.append(EffortPip(id: nextID, kind: .active))
        nextID += 1

        let estimated = estimatedPomodoros ?? 0
        let remaining = max(0, estimated - (completedPomodoros + 1))
        for _ in 0..<remaining {
            pips.append(EffortPip(id: nextID, kind: .remaining))
            nextID += 1
        }

        return pips
    }
}

public extension PomodoroEngine {
    /// Deterministic projection of engine state into a Live Activity snapshot (`nil` in `.ready` or `.breakTime`).
    func liveActivitySnapshot(at now: Date? = nil) -> FocusLiveActivitySnapshot? {
        let reference = now ?? currentDate
        let currentPhase = effectivePhase(at: reference)

        guard let activeSession else { return nil }

        let task = tasks.first(where: { $0.id == activeSession.taskID })
        let completedCount = completedPomodoroCount(for: activeSession.taskID)
        let estimatedCount = task?.estimatedPomodoros

        switch currentPhase {
        case .ready, .breakTime:
            return nil

        case .focusing, .overrun:
            let anchor = activeSession.lastResumedAt ?? reference
            let remainingAtAnchor = activeSession.plannedSeconds - activeSession.accumulatedActiveSeconds
            let plannedEndAt = anchor.addingTimeInterval(remainingAtAnchor)
            let effectiveStartAt = plannedEndAt.addingTimeInterval(-activeSession.plannedSeconds)
            let mode: FocusLiveActivitySnapshot.Mode = currentPhase == .overrun ? .overrun : .focusing

            return FocusLiveActivitySnapshot(
                sessionID: activeSession.sessionID,
                taskTitle: activeSession.taskTitle,
                mode: mode,
                startedAt: effectiveStartAt,
                plannedEndAt: plannedEndAt,
                pausedRemainingSeconds: nil,
                pausedOverrunSeconds: nil,
                completedPomodoros: completedCount,
                estimatedPomodoros: estimatedCount
            )

        case .paused:
            let elapsed = activeSession.accumulatedActiveSeconds
            let isOverrun = elapsed >= activeSession.plannedSeconds
            let pausedRemaining: TimeInterval? = isOverrun ? nil : max(0, activeSession.plannedSeconds - elapsed)
            let pausedOverrun: TimeInterval? = isOverrun ? max(0, elapsed - activeSession.plannedSeconds) : nil
            let plannedEndAt = activeSession.startedAt.addingTimeInterval(activeSession.plannedSeconds)

            return FocusLiveActivitySnapshot(
                sessionID: activeSession.sessionID,
                taskTitle: activeSession.taskTitle,
                mode: .paused,
                startedAt: activeSession.startedAt,
                plannedEndAt: plannedEndAt,
                pausedRemainingSeconds: pausedRemaining,
                pausedOverrunSeconds: pausedOverrun,
                completedPomodoros: completedCount,
                estimatedPomodoros: estimatedCount
            )
        }
    }
}
