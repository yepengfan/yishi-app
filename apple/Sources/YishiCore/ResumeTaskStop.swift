import Foundation

/// The end of the last visit to a task that counts as work, derived from the existing synced sessions.
struct ResumeTaskStop: Codable, Equatable, Sendable {
    /// Whole seconds of focus a visit needs, in total over its blocks.
    static let minimumVisitSeconds: TimeInterval = 60

    let taskID: UUID
    let endedAt: Date

    init(taskID: UUID, endedAt: Date) {
        self.taskID = taskID
        self.endedAt = endedAt
    }

    /// A visit is a run of blocks on one task today. A shorter visit, such as a wrong tap, changes nothing.
    init?(sessions: [FocusSession], excluding activeSessionID: UUID?, at now: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: now)
        let blocks = sessions.filter { session in
            session.endedAt >= today && session.endedAt <= now && session.id != activeSessionID
                && session.queueID == nil && session.actualSeconds > 0
        }.sorted { ($0.endedAt, $0.id.uuidString) > ($1.endedAt, $1.id.uuidString) }

        var visit: (last: FocusSession, seconds: TimeInterval)?
        for block in blocks {
            let isSameVisit = visit?.last.taskID == block.taskID
            visit = (isSameVisit ? visit?.last ?? block : block, (isSameVisit ? visit?.seconds ?? 0 : 0) + block.actualSeconds)
            if let visit, visit.seconds.rounded() >= Self.minimumVisitSeconds {
                self.init(taskID: visit.last.taskID, endedAt: visit.last.endedAt)
                return
            }
        }
        return nil
    }

    func taskID(on date: Date, calendar: Calendar) -> UUID? {
        endedAt <= date && calendar.isDate(endedAt, inSameDayAs: date) ? taskID : nil
    }
}
