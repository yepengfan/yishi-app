import Foundation

public struct TimerAlertRequest: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case focusEnd = "yishi.focus-end"
        case breakEnd = "yishi.break-over"
    }

    public let kind: Kind
    public let sessionID: UUID
    public let taskTitle: String
    public let fireDate: Date
    public var id: String { "\(kind.rawValue).\(sessionID.uuidString)" }

    public init(kind: Kind, sessionID: UUID, taskTitle: String, fireDate: Date) {
        self.kind = kind
        self.sessionID = sessionID
        self.taskTitle = taskTitle
        self.fireDate = fireDate
    }
}

public struct TimerAlertChanges: Sendable {
    public let schedule: [TimerAlertRequest]
    public let cancel: [String]
    public let requiredSlots: Int
}

extension PomodoroEngine {
    public func timerAlertChanges(pending: [String: TimerAlertRequest]) -> TimerAlertChanges {
        let now = currentDate
        let current = currentTimerAlerts(at: now)
        let upcoming = current.filter {
            $0.fireDate > now && ($0.kind == .focusEnd ? phase == .focusing : phase != .breakOver)
        }
        let retainedIDs = Set(current.filter { $0.fireDate > now || pending[$0.id] == $0 }.map(\.id))
        return TimerAlertChanges(
            schedule: upcoming.filter { pending[$0.id] != $0 },
            cancel: pending.keys.filter { !retainedIDs.contains($0) },
            requiredSlots: retainedIDs.count
        )
    }

    public func isCurrentTimerAlert(_ alert: TimerAlertRequest) -> Bool {
        currentTimerAlerts(at: currentDate).contains(alert)
    }

    private func currentTimerAlerts(at now: Date) -> [TimerAlertRequest] {
        guard settings.timerAlertsEnabled else { return [] }
        var alerts: [TimerAlertRequest] = []
        if phase == .focusing || phase == .overrun, let activeSession, let deadline = activeSession.countdownEnd {
            alerts.append(TimerAlertRequest(
                kind: .focusEnd, sessionID: activeSession.sessionID, taskTitle: activeSession.taskTitle, fireDate: deadline
            ))
        } else if let rest = breakContext,
                  let session = sessions.last(where: { $0.id == rest.sessionID }),
                  abs(session.actualSeconds - session.plannedSeconds) < 0.001, session.endedAt == rest.startedAt {
            // The system may still be delivering the focus alert as the engine enters the automatic break.
            alerts.append(TimerAlertRequest(
                kind: .focusEnd, sessionID: session.id, taskTitle: session.taskTitle, fireDate: rest.startedAt
            ))
        }
        if let rest = scheduledBreak ?? breakContext,
           phase == .focusing || phase == .breakTime || (phase == .breakOver && rest.endsAt <= now) {
            alerts.append(TimerAlertRequest(
                kind: .breakEnd, sessionID: rest.sessionID, taskTitle: rest.taskTitle, fireDate: rest.endsAt
            ))
        }
        return alerts
    }
}
