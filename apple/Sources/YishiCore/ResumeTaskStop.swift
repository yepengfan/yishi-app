import Foundation

/// The end of a visit to a task that counts as work, derived from the existing synced sessions.
struct ResumeTaskStop: Codable, Equatable, Sendable {
    /// Whole seconds of focus a visit needs, in total over its blocks.
    static let minimumVisitSeconds: TimeInterval = 60

    let taskID: UUID
    let endedAt: Date
}

extension PlanningHistory {
    /// The visits from the newest back. A visit is a run of blocks on one task on one day. A shorter visit, such as a
    /// wrong tap, changes nothing. Reads only as far back as the caller asks.
    func taskStops(
        at now: Date, excluding activeSessionID: UUID?, calendar: Calendar
    ) -> some Sequence<ResumeTaskStop> {
        sequence(state: taskBlocks[...]) { blocks in
            while let last = blocks.popLast() {
                guard last.endedAt <= now, last.id != activeSessionID else { continue }
                var seconds = last.actualSeconds
                while let block = blocks.last, block.taskID == last.taskID,
                      calendar.isDate(block.endedAt, inSameDayAs: last.endedAt) {
                    if block.id != activeSessionID { seconds += block.actualSeconds }
                    blocks.removeLast()
                }
                if seconds.rounded() >= ResumeTaskStop.minimumVisitSeconds {
                    return ResumeTaskStop(taskID: last.taskID, endedAt: last.endedAt)
                }
            }
            return nil
        }
    }
}

extension PlanningListGroups where Item: Identifiable, Item.ID == UUID {
    /// The one rule for the task that stands first: of the last work day, the task of this list with the newest visit.
    ///
    /// A completed or deleted task counts for that day. A task in Later does not, so it hides no other task.
    /// - Parameter stops: The visits, the newest first.
    func prioritizingResume(after stops: [ResumeTaskStop], calendar: Calendar) -> Self {
        let laterIDs = Set(later.map(\.id)), mainIDs = Set(main.map(\.id))
        let counted = stops.filter { !laterIDs.contains($0.taskID) }
        guard let lastWorkDay = counted.first?.endedAt else { return self }
        return prioritizingResume(counted.first {
            mainIDs.contains($0.taskID) && calendar.isDate($0.endedAt, inSameDayAs: lastWorkDay)
        }?.taskID)
    }
}

extension PomodoroEngine {
    /// The visits that can decide which task stands first, now or in a widget on a later day: back to the start of the
    /// last work day. Those to tasks in Later are among them, because they count once their day arrives.
    func recentTaskStops(at now: Date, calendar: Calendar) -> [ResumeTaskStop] {
        var stops: [ResumeTaskStop] = []
        var lastWorkDay: Date?
        for stop in planningHistory.taskStops(at: now, excluding: activeSession?.sessionID, calendar: calendar) {
            if let lastWorkDay, !calendar.isDate(stop.endedAt, inSameDayAs: lastWorkDay) { break }
            stops.append(stop)
            if lastWorkDay == nil, !isTaskInLater(stop.taskID, at: now, calendar: calendar) { lastWorkDay = stop.endedAt }
        }
        return stops
    }
}
