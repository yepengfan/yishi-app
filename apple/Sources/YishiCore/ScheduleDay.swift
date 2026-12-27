import Foundation

/// A read-only projection of calendar and focus activity onto one local calendar day.
public struct ScheduleDay: Sendable {
    public struct Event: Identifiable, Sendable {
        public let event: CalendarEvent
        public let interval: DateInterval
        public var id: CalendarEvent.OccurrenceID { event.occurrenceID }
        public var isFree: Bool { event.availability == .free }
    }

    public struct Focus: Identifiable, Sendable {
        public enum Status: Sendable {
            case completed, stoppedEarly, overrun, running, paused
        }

        public let id: UUID
        public let taskID: UUID
        public let title: String
        public let interval: DateInterval
        public let fullInterval: DateInterval
        public let spentSeconds: TimeInterval
        public let actualSeconds: TimeInterval
        public let overrunStart: Date?
        public let status: Status
        let pip: EffortPip.Kind
    }

    public struct Task: Identifiable, Sendable {
        public let id: UUID
        public let title: String
        public let spentSeconds: TimeInterval
        public let pips: [EffortPip]
    }

    public let interval: DateInterval?
    public let events: [Event]
    public let focus: [Focus]
    public let tasks: [Task]

    public var busyEvents: [Event] { events.filter { !$0.isFree } }
    public var scheduledSeconds: TimeInterval { busyEvents.reduce(0) { $0 + $1.interval.duration } }
    /// Sessions that ended on this day after finishing. A session across midnight counts once.
    public var completedPomodoros: Int { focus.count { $0.pip == .completed } }
    public var spentSeconds: TimeInterval { tasks.reduce(0) { $0 + $1.spentSeconds } }

    public init(
        day: Date, now: Date, calendar: Calendar, events: [CalendarEvent], hiddenCalendarIDs: Set<String> = [],
        sessions: [FocusSession], activeSession: ActiveSessionContext?, taskTitles: [UUID: String] = [:]
    ) {
        let bounds = calendar.dateInterval(of: .day, for: day)
        interval = bounds
        self.events = bounds.map { Self.projectEvents(events, hiddenIDs: hiddenCalendarIDs, in: $0) } ?? []
        focus = bounds.map { Self.projectFocus(sessions, active: activeSession, now: now, in: $0) } ?? []
        let grouped = Dictionary(grouping: focus, by: \.taskID)
        tasks = grouped.map { id, blocks in
            Task(
                id: id,
                title: taskTitles[id] ?? blocks.last?.title ?? "",
                spentSeconds: blocks.reduce(0) { $0 + $1.spentSeconds },
                pips: Self.pips(for: blocks)
            )
        }.sorted { lhs, rhs in
            if lhs.spentSeconds != rhs.spentSeconds { return lhs.spentSeconds > rhs.spentSeconds }
            if lhs.title != rhs.title { return lhs.title < rhs.title }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    private static func pips(for blocks: [Focus]) -> [EffortPip] {
        let finished = blocks.filter { $0.pip != .active }.map {
            EffortPip.FinishedBlock(
                id: $0.id, startedAt: $0.fullInterval.start, endedAt: $0.fullInterval.end, kind: $0.pip
            )
        }
        return EffortPip.project(
            finished: EffortPip.inOrder(finished), isActive: finished.count < blocks.count, estimated: 0
        )
    }

    private static func projectEvents(_ events: [CalendarEvent], hiddenIDs: Set<String>, in bounds: DateInterval) -> [Event] {
        DayTimelineEngine.filteredRibbonEvents(from: events, hiddenCalendarIDs: hiddenIDs).compactMap { event in
            clipped(event.startDate, event.endDate, to: bounds).map { Event(event: event, interval: $0) }
        }
    }

    private static func projectFocus(
        _ sessions: [FocusSession], active: ActiveSessionContext?, now: Date, in bounds: DateInterval
    ) -> [Focus] {
        guard bounds.start <= now else { return [] }
        var result = sessions.compactMap { session in
            focusBlock(for: session, status: recordedStatus(session), in: bounds)
        }
        if let active, !sessions.contains(where: { $0.id == active.sessionID }) {
            let actual = active.elapsedActiveSeconds(at: now)
            let end = if active.lastResumedAt == nil {
                active.lastPausedAt ?? active.startedAt.addingTimeInterval(actual)
            } else {
                now
            }
            let projected = FocusSession(
                id: active.sessionID, taskID: active.taskID, taskTitle: active.taskTitle,
                startedAt: active.startedAt, endedAt: end, plannedSeconds: active.plannedSeconds,
                actualSeconds: actual, outcome: .interrupted
            )
            let status: Focus.Status = active.lastResumedAt == nil ? .paused : .running
            if let block = focusBlock(for: projected, status: status, active: active, in: bounds) {
                result.append(block)
            }
        }
        return result.sorted {
            if $0.interval.start != $1.interval.start { return $0.interval.start < $1.interval.start }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    private static func recordedStatus(_ session: FocusSession) -> Focus.Status {
        if session.actualSeconds > session.plannedSeconds { return .overrun }
        return session.outcome == .completed ? .completed : .stoppedEarly
    }

    private static func focusBlock(
        for session: FocusSession, status: Focus.Status, active: ActiveSessionContext? = nil, in bounds: DateInterval
    ) -> Focus? {
        guard let interval = clipped(session.startedAt, session.endedAt, to: bounds) else { return nil }
        let full = DateInterval(start: session.startedAt, end: session.endedAt)
        // A record has overall active time but no timestamps for its paused spans.
        let spentSeconds = active?.lastResumedAt.map { resumed in
            let prior = apportionedSeconds(
                active?.accumulatedActiveSeconds ?? 0, from: full.start, to: resumed, in: interval
            )
            let current = clipped(resumed, full.end, to: interval)?.duration ?? 0
            return prior + current
        } ?? session.actualSeconds * (interval.duration / full.duration)
        let overrunStart: Date? = if session.actualSeconds > session.plannedSeconds {
            active?.countdownEnd ?? full.start.addingTimeInterval(full.duration * session.plannedSeconds / session.actualSeconds)
        } else {
            nil
        }
        // A session belongs to the day it ends. An earlier day keeps its own minutes as partial effort,
        // so a session across midnight is one completion.
        let pip: EffortPip.Kind = if full.end > bounds.end {
            .partial(actualSeconds: spentSeconds)
        } else {
            switch status {
            case .paused, .running: .active
            case .stoppedEarly: .partial(actualSeconds: spentSeconds)
            case .completed, .overrun: .completed
            }
        }
        return Focus(
            id: session.id, taskID: session.taskID, title: session.taskTitle,
            interval: interval, fullInterval: full, spentSeconds: spentSeconds,
            actualSeconds: session.actualSeconds, overrunStart: overrunStart, status: status, pip: pip
        )
    }

    private static func apportionedSeconds(
        _ seconds: TimeInterval, from start: Date, to end: Date, in bounds: DateInterval
    ) -> TimeInterval {
        guard let overlap = clipped(start, end, to: bounds) else { return 0 }
        return seconds * (overlap.duration / end.timeIntervalSince(start))
    }

    private static func clipped(_ start: Date, _ end: Date, to bounds: DateInterval) -> DateInterval? {
        let start = max(start, bounds.start)
        let end = min(end, bounds.end)
        guard start < end else { return nil }
        return DateInterval(start: start, end: end)
    }
}
