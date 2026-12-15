import Foundation

/// Pure domain snapshot representing an active Pomodoro Live Activity state.
public struct FocusLiveActivitySnapshot: Codable, Hashable, Sendable {
    public static let effortDotLimit = 6

    /// Sends only drawable durations to ActivityKit, with totals for accessibility.
    public struct PartialEffort: Codable, Hashable, Sendable {
        public let visibleSeconds: [TimeInterval]
        public let count: Int
        public let totalSeconds: TimeInterval

        init?(durations: [TimeInterval], completed: Int) {
            guard !durations.isEmpty else { return nil }
            visibleSeconds = Array(durations.prefix(max(0, effortDotLimit - completed)))
            count = durations.count
            totalSeconds = durations.reduce(0, +)
        }
    }

    public enum Mode: String, Codable, Hashable, Sendable {
        case focusing
        case paused
        case overrun
        case breakTime
        case breakOver
    }

    public enum Tint: Equatable, Sendable {
        case terracotta
        case slate
    }

    public enum Timer: Equatable, Sendable {
        case countdown(ClosedRange<Date>)
        case elapsed(since: Date)
        case fixed(String)
    }

    public enum Ring: Equatable, Sendable {
        case countdown(ClosedRange<Date>)
        case fixed(Double)
    }

    public let sessionID: UUID
    public let target: TimerTarget?
    public let taskTitle: String
    public let mode: Mode
    /// Effective start of the planned focus interval (adjusted for pauses).
    public let startedAt: Date
    /// Effective end of the planned focus interval (countdown end in `.focusing`, count-up anchor in `.overrun`).
    public let plannedEndAt: Date
    public let automaticBreakEndAt: Date?
    /// Remaining countdown seconds when paused before planned end; `nil` otherwise.
    public let pausedRemainingSeconds: TimeInterval?
    /// Elapsed overrun seconds when paused during flow overrun; `nil` otherwise.
    public let pausedOverrunSeconds: TimeInterval?
    public let completedPomodoros: Int
    public let partialEffort: PartialEffort?
    public let estimatedPomodoros: Int?

    public init(
        sessionID: UUID,
        target: TimerTarget? = nil,
        taskTitle: String,
        mode: Mode,
        startedAt: Date,
        plannedEndAt: Date,
        automaticBreakEndAt: Date? = nil,
        pausedRemainingSeconds: TimeInterval? = nil,
        pausedOverrunSeconds: TimeInterval? = nil,
        completedPomodoros: Int,
        partialEffort: PartialEffort? = nil,
        estimatedPomodoros: Int?
    ) {
        self.sessionID = sessionID
        self.target = target
        self.taskTitle = taskTitle
        self.mode = mode
        self.startedAt = startedAt
        self.plannedEndAt = plannedEndAt
        self.automaticBreakEndAt = automaticBreakEndAt
        self.pausedRemainingSeconds = pausedRemainingSeconds.map { max(0, $0) }
        self.pausedOverrunSeconds = pausedOverrunSeconds.map { max(0, $0) }
        self.completedPomodoros = max(0, completedPomodoros)
        self.partialEffort = partialEffort
        self.estimatedPomodoros = estimatedPomodoros.flatMap { $0 > 0 ? $0 : nil }
    }

    public var deepLinkURL: URL? { target?.deepLinkURL ?? URL(string: "yishi://focus") }

    public var tint: Tint {
        switch mode {
        case .focusing: .terracotta
        case .paused: isPausedInOverrun ? .slate : .terracotta
        case .overrun, .breakTime, .breakOver: .slate
        }
    }

    public var timer: Timer {
        switch mode {
        case .focusing, .breakTime: .countdown(startedAt...plannedEndAt)
        case .overrun: .elapsed(since: plannedEndAt)
        case .paused: .fixed(formattedPausedTime)
        case .breakOver: .fixed("0:00")
        }
    }

    public var ring: Ring {
        switch timer {
        case .countdown(let interval): .countdown(interval)
        case .elapsed: .fixed(1)
        case .fixed: .fixed(mode == .breakOver || isPausedInOverrun ? 1 : pausedProgress)
        }
    }

    /// Planned focus block duration in seconds.
    public var plannedDuration: TimeInterval {
        max(1, plannedEndAt.timeIntervalSince(startedAt))
    }

    /// True when paused after the planned focus duration has already completed.
    public var isPausedInOverrun: Bool {
        mode == .paused && pausedOverrunSeconds != nil
    }

    /// Effective mode accounting for ActivityKit staleness once `plannedEndAt` passes while backgrounded.
    public func effectiveMode(isStale: Bool, at date: Date = .now) -> Mode {
        if mode == .focusing && isStale {
            if let automaticBreakEndAt { return date < automaticBreakEndAt ? .breakTime : .breakOver }
            return .overrun
        }
        if mode == .breakTime && (isStale || date >= plannedEndAt) { return .breakOver }
        return mode
    }

    /// Resolves a previously published deadline when the widget renders without an app update.
    public func rendered(isStale: Bool, at date: Date) -> Self {
        let projectedMode = effectiveMode(isStale: isStale, at: date)
        guard projectedMode != mode else { return self }
        let isBreak = projectedMode == .breakTime || projectedMode == .breakOver
        let interval = isBreak ? breakInterval : startedAt...plannedEndAt
        return Self(
            sessionID: sessionID,
            target: target,
            taskTitle: taskTitle,
            mode: projectedMode,
            startedAt: interval.lowerBound,
            plannedEndAt: interval.upperBound,
            completedPomodoros: completedPomodoros + (isBreak && mode == .focusing ? 1 : 0),
            partialEffort: partialEffort,
            estimatedPomodoros: estimatedPomodoros
        )
    }

    private var breakInterval: ClosedRange<Date> {
        if let automaticBreakEndAt { return plannedEndAt...automaticBreakEndAt }
        return startedAt...plannedEndAt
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

    /// Remaining fraction of a paused focus countdown.
    private var pausedProgress: Double {
        min(1, (pausedRemainingSeconds ?? 0) / plannedDuration)
    }

    /// Non-nil timestamp when the app should automatically tick from `.focusing` to `.overrun`.
    public var autoTransitionDate: Date? {
        mode == .focusing || mode == .breakTime ? plannedEndAt : nil
    }

    private var usedEffortDotCount: Int {
        completedPomodoros + (partialEffort?.count ?? 0) + (hasActiveEffortDot ? 1 : 0)
    }

    private var hasActiveEffortDot: Bool {
        mode != .breakTime && mode != .breakOver
    }

    public var remainingEffortDotCount: Int {
        max(0, (estimatedPomodoros ?? 0) - usedEffortDotCount)
    }

    public var hasMoreEffortDots: Bool {
        max(usedEffortDotCount, estimatedPomodoros ?? 0) > Self.effortDotLimit
    }

    /// Ordered effort pips in the six slots the Live Activity can display.
    public var effortPips: [EffortPip] {
        let completed = min(completedPomodoros, Self.effortDotLimit)
        let partials = (partialEffort?.visibleSeconds ?? []).prefix(Self.effortDotLimit - completed)
        return EffortPip.project(
            completed: completed,
            partialSeconds: Array(partials),
            isActive: hasActiveEffortDot && completed + partials.count < Self.effortDotLimit,
            estimated: min(estimatedPomodoros ?? 0, Self.effortDotLimit)
        )
    }
}

public extension PomodoroEngine {
    func systemLiveActivitySnapshot() -> FocusLiveActivitySnapshot? {
        guard let snapshot = liveActivitySnapshot() else { return nil }
        return FocusLiveActivitySnapshot(
            sessionID: snapshot.sessionID,
            target: snapshot.target,
            taskTitle: snapshot.taskTitle,
            mode: snapshot.mode,
            startedAt: systemDate(for: snapshot.startedAt),
            plannedEndAt: systemDate(for: snapshot.plannedEndAt),
            automaticBreakEndAt: snapshot.automaticBreakEndAt.map { systemDate(for: $0) },
            pausedRemainingSeconds: snapshot.pausedRemainingSeconds,
            pausedOverrunSeconds: snapshot.pausedOverrunSeconds,
            completedPomodoros: snapshot.completedPomodoros,
            partialEffort: snapshot.partialEffort,
            estimatedPomodoros: snapshot.estimatedPomodoros
        )
    }

    /// Deterministic projection of engine state into a Live Activity snapshot.
    func liveActivitySnapshot(at now: Date? = nil) -> FocusLiveActivitySnapshot? {
        let reference = now ?? currentDate
        let projection = timerProjection(at: reference)
        let currentPhase = projection.phase

        if currentPhase == .breakTime || currentPhase == .breakOver,
           let rest = projection.rest {
            let taskID = activeSession?.taskID ?? sessions.last(where: { $0.id == rest.sessionID })?.taskID
            let task = tasks.first { $0.id == taskID }
            let completedCount = taskID.map { projectedCompletedPomodoroCount(for: $0, in: projection) } ?? 0
            return FocusLiveActivitySnapshot(
                sessionID: rest.sessionID,
                target: rest.target ?? taskID.map(TimerTarget.task),
                taskTitle: rest.taskTitle,
                mode: currentPhase == .breakTime ? .breakTime : .breakOver,
                startedAt: rest.startedAt,
                plannedEndAt: rest.endsAt,
                completedPomodoros: completedCount,
                partialEffort: taskID.flatMap { liveActivityPartialEffort(for: $0, completed: completedCount) },
                estimatedPomodoros: task.map { estimatedEffortPipCount(for: $0) }
            )
        }
        guard let activeSession else { return nil }

        let task = tasks.first(where: { $0.id == activeSession.taskID })
        let completedCount = projectedCompletedPomodoroCount(for: activeSession.taskID, in: projection)
        let estimatedCount = task.map { estimatedEffortPipCount(for: $0) }
        let partialEffort = liveActivityPartialEffort(for: activeSession.taskID, completed: completedCount)

        switch currentPhase {
        case .ready, .breakTime, .breakOver:
            return nil

        case .focusing, .overrun:
            let anchor = activeSession.lastResumedAt ?? reference
            let remainingAtAnchor = activeSession.plannedSeconds - activeSession.accumulatedActiveSeconds
            let plannedEndAt = anchor.addingTimeInterval(remainingAtAnchor)
            let effectiveStartAt = plannedEndAt.addingTimeInterval(-activeSession.plannedSeconds)
            let mode: FocusLiveActivitySnapshot.Mode = currentPhase == .overrun ? .overrun : .focusing

            return FocusLiveActivitySnapshot(
                sessionID: activeSession.sessionID,
                target: activeTimerTarget,
                taskTitle: activeSession.taskTitle,
                mode: mode,
                startedAt: effectiveStartAt,
                plannedEndAt: plannedEndAt,
                automaticBreakEndAt: scheduledBreak?.endsAt,
                pausedRemainingSeconds: nil,
                pausedOverrunSeconds: nil,
                completedPomodoros: completedCount,
                partialEffort: partialEffort,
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
                target: activeTimerTarget,
                taskTitle: activeSession.taskTitle,
                mode: .paused,
                startedAt: activeSession.startedAt,
                plannedEndAt: plannedEndAt,
                pausedRemainingSeconds: pausedRemaining,
                pausedOverrunSeconds: pausedOverrun,
                completedPomodoros: completedCount,
                partialEffort: partialEffort,
                estimatedPomodoros: estimatedCount
            )
        }
    }

    private func liveActivityPartialEffort(for taskID: UUID, completed: Int) -> FocusLiveActivitySnapshot.PartialEffort? {
        .init(durations: partialFocusSeconds(for: taskID), completed: completed)
    }
}
