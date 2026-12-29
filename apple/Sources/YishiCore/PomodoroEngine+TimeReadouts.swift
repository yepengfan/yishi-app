import Foundation

public enum FocusTimerAccent: Sendable {
    case terracotta
    case slate
}

struct FocusTimerProjection {
    let phase: PomodoroPhase
    let rest: BreakContext?
    let elapsedAutomaticBlock: ActiveSessionContext?

    init(
        phase: PomodoroPhase,
        rest: BreakContext? = nil,
        elapsedAutomaticBlock: ActiveSessionContext? = nil
    ) {
        self.phase = phase
        self.rest = rest
        self.elapsedAutomaticBlock = elapsedAutomaticBlock
    }
}

extension PomodoroEngine {
    /// How long Break over stays before the timer goes away by itself.
    public nonisolated static let breakOverSeconds: TimeInterval = 10 * 60

    /// Known ahead of time so system surfaces can transition while the app is suspended.
    public var scheduledBreak: BreakContext? {
        guard phase == .focusing, runningSettings.endBehavior == .automaticBreak,
              let active = activeSession, let deadline = active.countdownEnd else { return nil }
        return BreakContext(
            startedAt: deadline, durationSeconds: TimeInterval(runningSettings.breakMinutes * 60),
            target: activeTimerTarget, sessionID: active.sessionID, taskTitle: active.taskTitle
        )
    }

    public var nextTransitionDate: Date? {
        switch phase {
        case .focusing: activeSession?.countdownEnd
        case .breakTime: breakContext?.endsAt
        case .breakOver: breakContext?.closesAt
        case .ready, .paused, .overrun: nil
        }
    }

    /// When the timer goes away with no further action. Nil without a timer that ends by itself.
    public var timerClosesAt: Date? {
        (breakContext ?? scheduledBreak).map { systemDate(for: $0.closesAt) }
    }

    /// The stable interval for a system-driven countdown on clocks that follow wall time.
    public func wallClockCountdown(at now: Date) -> ClosedRange<Date>? {
        guard supportsWallClockCountdown else { return nil }
        let projection = timerProjection(at: now)
        switch projection.phase {
        case .focusing:
            guard let activeSession, let end = activeSession.countdownEnd else { return nil }
            return end.addingTimeInterval(-max(0, activeSession.plannedSeconds))...end
        case .breakTime:
            guard let rest = projection.rest else { return nil }
            return rest.startedAt...rest.endsAt
        case .ready, .paused, .overrun, .breakOver:
            return nil
        }
    }

    /// Computes the live phase without mutating state (safe during view rendering).
    public func effectivePhase(at now: Date) -> PomodoroPhase {
        timerProjection(at: now).phase
    }

    public func timerAccent(at now: Date) -> FocusTimerAccent {
        switch effectivePhase(at: now) {
        case .ready, .focusing: .terracotta
        case .paused: overrunSeconds(at: now) > 0 ? .slate : .terracotta
        case .breakTime, .breakOver, .overrun: .slate
        }
    }

    func timerProjection(at now: Date) -> FocusTimerProjection {
        switch phase {
        case .focusing:
            guard let activeSession, let deadline = activeSession.countdownEnd, now >= deadline else {
                return FocusTimerProjection(phase: .focusing)
            }
            guard let scheduledBreak else { return FocusTimerProjection(phase: .overrun) }
            return FocusTimerProjection(
                phase: scheduledBreak.phase(at: now), rest: scheduledBreak, elapsedAutomaticBlock: activeSession
            )
        case .breakTime:
            return FocusTimerProjection(phase: breakContext?.phase(at: now) ?? .ready, rest: breakContext)
        case .breakOver:
            let isClosed = breakContext.map { now >= $0.closesAt } ?? true
            return FocusTimerProjection(phase: isClosed ? .ready : .breakOver, rest: breakContext)
        case .ready, .paused, .overrun:
            return FocusTimerProjection(phase: phase, rest: breakContext)
        }
    }

    /// Reconciles elapsed time at the original deadline, even after suspension.
    public func tick(at now: Date? = nil) {
        let reference = now ?? currentDate
        finishExpiredDeletion(at: reference)
        let projection = timerProjection(at: reference)
        guard projection.phase != phase else { return }
        if projection.elapsedAutomaticBlock != nil, let rest = projection.rest {
            finishSession(at: rest.startedAt, outcome: .completed, startBreak: true, scheduledBreak: rest)
        }
        if projection.phase == .breakOver {
            finishBreak(at: reference)
        } else if projection.phase == .ready {
            discardBreak()
            persist()
        } else if phase != projection.phase {
            phase = projection.phase
            persist()
        }
        if discardUnavailableBreak() { persist() }
    }

    public func elapsedFocusSeconds(at now: Date? = nil) -> TimeInterval {
        guard let activeSession else { return 0 }
        return activeSession.elapsedActiveSeconds(at: now ?? currentDate)
    }

    /// Projects the running session's active-time origin onto the display's wall clock.
    public func activeFocusAnchor(relativeTo wallNow: Date) -> Date? {
        guard let activeSession, activeSession.lastResumedAt != nil else { return nil }
        let now = currentDate
        let anchor = now.addingTimeInterval(-activeSession.elapsedActiveSeconds(at: now))
        return wallNow.addingTimeInterval(systemDate(for: anchor).timeIntervalSince(systemDate(for: now)))
    }

    public func remainingFocusSeconds(at now: Date? = nil) -> TimeInterval {
        guard let activeSession else { return selectedDurationSeconds }
        return max(0, activeSession.plannedSeconds - activeSession.elapsedActiveSeconds(at: now ?? currentDate))
    }

    public func overrunSeconds(at now: Date? = nil) -> TimeInterval {
        guard let activeSession else { return 0 }
        return max(0, activeSession.elapsedActiveSeconds(at: now ?? currentDate) - activeSession.plannedSeconds)
    }

    /// Second-lap overrun progress (`0.0...1.0`) measured against the planned focus duration.
    public func overrunProgress(at now: Date? = nil) -> Double {
        guard let activeSession, activeSession.plannedSeconds > 0 else { return 0.0 }
        let overrun = overrunSeconds(at: now)
        guard overrun > 0 else { return 0.0 }
        return min(1.0, overrun / activeSession.plannedSeconds)
    }

    public func remainingBreakSeconds(at now: Date? = nil) -> TimeInterval {
        let reference = now ?? currentDate
        guard let rest = breakContext ?? scheduledBreak, reference >= rest.startedAt else { return 0 }
        return rest.remainingSeconds(at: reference)
    }

    public func ringProgress(at now: Date? = nil) -> Double {
        let reference = now ?? currentDate
        switch effectivePhase(at: reference) {
        case .ready:
            return 1.0
        case .breakOver:
            return 0.0
        case .focusing, .paused:
            guard let activeSession, activeSession.plannedSeconds > 0 else { return 1.0 }
            let remaining = remainingFocusSeconds(at: reference)
            return max(0.0, min(1.0, remaining / activeSession.plannedSeconds))
        case .overrun:
            return 1.0
        case .breakTime:
            guard let breakContext = breakContext ?? scheduledBreak else { return 0.0 }
            let remaining = breakContext.remainingSeconds(at: reference)
            return max(0.0, min(1.0, remaining / breakContext.durationSeconds))
        }
    }

    public func displayTimeText(at now: Date? = nil) -> String {
        let reference = now ?? currentDate
        switch effectivePhase(at: reference) {
        case .ready:
            return TimerFormatter.formatCountdown(remainingSeconds: selectedDurationSeconds)
        case .focusing, .paused:
            let elapsed = elapsedFocusSeconds(at: reference)
            if let activeSession, elapsed >= activeSession.plannedSeconds {
                return TimerFormatter.formatOverrun(overrunSeconds: elapsed - activeSession.plannedSeconds)
            }
            return TimerFormatter.formatCountdown(remainingSeconds: remainingFocusSeconds(at: reference))
        case .overrun:
            return TimerFormatter.formatOverrun(overrunSeconds: overrunSeconds(at: reference))
        case .breakTime, .breakOver:
            return TimerFormatter.formatCountdown(remainingSeconds: remainingBreakSeconds(at: reference))
        }
    }

    public func menuBarCompactTimeText(at now: Date? = nil) -> String? {
        let reference = now ?? currentDate
        switch effectivePhase(at: reference) {
        case .ready:
            return nil
        case .breakOver:
            return TimerFormatter.formatCountdown(remainingSeconds: 0)
        case .focusing, .paused, .overrun, .breakTime:
            return displayTimeText(at: reference)
        }
    }

    public func ribbonSegments(at now: Date? = nil) -> [FocusRibbonSegment] {
        let reference = now ?? currentDate
        return RollingFocusWindow.segments(
            from: sessions,
            activeSession: activeSession,
            endingAt: reference
        )
    }
}
