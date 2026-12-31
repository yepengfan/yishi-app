import Foundation

/// A span in which a focus session was paused.
public struct FocusPause: Codable, Hashable, Sendable {
    public let startedAt: Date
    public let endedAt: Date

    public init(startedAt: Date, endedAt: Date) {
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
    }
}

/// Where a recorded session should end.
public enum SessionEnd: Equatable, Sendable {
    /// Where the record ends now.
    case recorded
    /// Where its planned time was over.
    case planned
    case at(Date)
}

extension FocusSession {
    public static let shortestCorrection: TimeInterval = 60

    public var ranPastPlan: Bool { actualSeconds > plannedSeconds }

    /// The same session with another end. Its length and its kind follow.
    ///
    /// A session that was completed before its plan was over stays completed, because its task was done.
    public func ending(_ end: SessionEnd) -> FocusSession {
        let date: Date
        let seconds: TimeInterval
        switch end {
        case .recorded:
            return self
        case .planned:
            (date, seconds) = (self.date(afterActive: plannedSeconds), plannedSeconds)
        case .at(let chosen):
            guard chosen != endedAt else { return self }
            (date, seconds) = (chosen, max(Self.shortestCorrection, activeSeconds(until: chosen)))
        }
        let outcome: SessionOutcome = if seconds >= plannedSeconds {
            .completed
        } else if actualSeconds >= plannedSeconds {
            .interrupted
        } else {
            self.outcome
        }
        return FocusSession(
            id: id, taskID: taskID, taskTitle: taskTitle, startedAt: startedAt, endedAt: date,
            plannedSeconds: plannedSeconds, actualSeconds: seconds, outcome: outcome,
            queueID: queueID, queueItemID: queueItemID, pauses: pauses
        )
    }

    /// The data file rounds dates to whole seconds, so a stored record can differ by less than one.
    func hasSameTime(as other: FocusSession) -> Bool {
        id == other.id && actualSeconds == other.actualSeconds && abs(endedAt.timeIntervalSince(other.endedAt)) < 1
    }

    /// Pause time whose place is unknown, because an older version recorded only its sum. It counts as before any end.
    private var unplacedPause: TimeInterval {
        let placed = pausedSeconds(until: endedAt)
        let unplaced = endedAt.timeIntervalSince(startedAt) - actualSeconds - placed
        // The data file rounds dates to whole seconds, but not the length.
        return unplaced < 2 + Double(pauses?.count ?? 0) ? 0 : unplaced
    }

    private func pausedSeconds(until end: Date) -> TimeInterval {
        (pauses ?? []).reduce(0) { total, pause in
            total + max(0, min(pause.endedAt, end).timeIntervalSince(max(pause.startedAt, startedAt)))
        }
    }

    private func activeSeconds(until end: Date) -> TimeInterval {
        end.timeIntervalSince(startedAt) - unplacedPause - pausedSeconds(until: end)
    }

    private func date(afterActive seconds: TimeInterval) -> Date {
        var date = startedAt.addingTimeInterval(unplacedPause + seconds)
        for pause in (pauses ?? []).sorted(by: { $0.startedAt < $1.startedAt }) where pause.startedAt < date {
            date += pause.endedAt.timeIntervalSince(max(pause.startedAt, startedAt))
        }
        return date
    }
}

/// A timer that ran so far past its plan that the person says first how much time to record.
///
/// All values are from the moment of the question, so the record is what the question offered.
public struct LongOverrun: Equatable, Identifiable, Sendable {
    public static let threshold: TimeInterval = 60 * 60

    public let target: TimerTarget
    /// The record with all of its time.
    public let session: FocusSession

    public var id: UUID { session.id }
    public var overrunSeconds: TimeInterval { session.actualSeconds - session.plannedSeconds }
    public var endRange: ClosedRange<Date> {
        session.startedAt.addingTimeInterval(FocusSession.shortestCorrection)...session.endedAt
    }
}

/// A corrected session that can still be set back.
public struct SessionChangeUndoNotice: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let session: FocusSession
    let original: FocusSession
    public let changedAt: Date

    public var expiresAt: Date { changedAt.addingTimeInterval(CompletedTaskUndoNotice.defaultDisplayDuration) }
}

extension PomodoroEngine {
    /// The running or paused timer if it is 60 minutes or more past its plan. Paused time does not count.
    public func longOverrun() -> LongOverrun? {
        tick()
        guard scheduledBreak == nil, let active = activeSession, let target = activeTimerTarget else { return nil }
        let now = currentDate
        guard active.elapsedActiveSeconds(at: now) - active.plannedSeconds >= LongOverrun.threshold else { return nil }
        return LongOverrun(target: target, session: active.recorded(endingAt: now, outcome: .completed))
    }

    /// Runs an action that ends the timer, and records the chosen time instead of all of it.
    public func record(_ overrun: LongOverrun, ending end: SessionEnd, then action: () -> Void) {
        guard activeSession?.sessionID == overrun.id else { return }
        chosenRecord = overrun.session.ending(end)
        defer { chosenRecord = nil }
        action()
    }

    /// Whether completing this task from a widget needs the question, which only the app can ask.
    package func asksBeforeCompletingWidgetTask(_ id: UUID, displayedStepID: UUID?) -> Bool {
        displayedStepID == nil && tasks.contains { $0.id == id && $0.isOpenForPlanning && $0.nextStep == nil }
            && longOverrun()?.target == .task(id)
    }

    package func requestCompletion(of id: UUID) { requestedCompletion = .task(id) }

    package func takeRequestedCompletion() -> TimerTarget? {
        defer { requestedCompletion = nil }
        return requestedCompletion
    }

    /// The ends that a recorded session can get: a minute after its start up to the next session, or to now.
    public func sessionEndRange(_ id: UUID) -> ClosedRange<Date>? {
        guard let session = sessions.first(where: { $0.id == id }) else { return nil }
        let others = sessions.filter { $0.id != id }.map(\.startedAt) + [activeSession?.startedAt].compactMap(\.self)
        let next = others.filter { $0 >= session.startedAt }.min() ?? .distantFuture
        let first = session.startedAt.addingTimeInterval(FocusSession.shortestCorrection)
        let last = max(min(next, currentDate), session.endedAt)
        return first <= last ? first...last : nil
    }

    public func changeSessionEnd(_ id: UUID, to end: SessionEnd) {
        guard let range = sessionEndRange(id), let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        let original = sessions[index]
        let end = if case .at(let date) = end {
            SessionEnd.at(min(max(date, range.lowerBound), range.upperBound))
        } else {
            end
        }
        let changed = original.ending(end)
        guard changed != original else { return }
        replaceSession(at: index, with: changed)
        heldDeletion = nil
        pendingMove = nil
        pendingUndoCompletion = nil
        pendingRestore = nil
        pendingQueueItemUndo = nil
        pendingSessionChange = SessionChangeUndoNotice(
            id: UUID(), session: changed, original: original, changedAt: currentDate
        )
        persist()
    }

    public func undoSessionChange() {
        guard let notice = pendingSessionChange, currentDate < notice.expiresAt,
              let index = sessions.firstIndex(where: { $0.id == notice.session.id }) else { return }
        pendingSessionChange = nil
        replaceSession(at: index, with: notice.original)
        persist()
    }

    public func deleteSession(_ id: UUID) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        let session = sessions.remove(at: index)
        addQueueTime(-session.actualSeconds, of: session)
        hold(.session(session), .session(id), title: session.taskTitle, at: index, wasSelected: false)
        pendingUndoCompletion = nil
        pendingRestore = nil
        pendingQueueItemUndo = nil
        persist()
    }

    private func replaceSession(at index: Int, with session: FocusSession) {
        addQueueTime(session.actualSeconds - sessions[index].actualSeconds, of: session)
        sessions[index] = session
    }

    private func addQueueTime(_ seconds: TimeInterval, of session: FocusSession) {
        var snapshot = FocusStoreSnapshot(queues: queues)
        snapshot.addQueueTime(seconds, of: session)
        queues = snapshot.queues
    }
}

extension FocusStoreSnapshot {
    mutating func addQueueTime(_ seconds: TimeInterval, of session: FocusSession) {
        guard let queue = queues.firstIndex(where: { $0.id == session.queueID }),
              let item = queues[queue].items.firstIndex(where: { $0.id == session.queueItemID }) else { return }
        queues[queue].items[item].spentSeconds = max(0, queues[queue].items[item].spentSeconds + seconds)
    }
}
