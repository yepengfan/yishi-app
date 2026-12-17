import Foundation

/// The most recent recorded task timer stop, derived from the existing synced sessions.
struct ResumeTaskStop: Codable, Equatable, Sendable {
    let taskID: UUID
    let endedAt: Date

    init(taskID: UUID, endedAt: Date) {
        self.taskID = taskID
        self.endedAt = endedAt
    }

    init?(sessions: [FocusSession], excluding activeSessionID: UUID?, at now: Date) {
        guard let stop = sessions.lazy.filter({ session in
            session.id != activeSessionID && session.queueID == nil && session.actualSeconds > 0 && session.endedAt <= now
        }).max(by: { lhs, rhs in
            (lhs.endedAt, lhs.id.uuidString) < (rhs.endedAt, rhs.id.uuidString)
        }) else { return nil }
        self.init(taskID: stop.taskID, endedAt: stop.endedAt)
    }

    func taskID(on date: Date, calendar: Calendar) -> UUID? {
        endedAt <= date && calendar.isDate(endedAt, inSameDayAs: date) ? taskID : nil
    }
}
