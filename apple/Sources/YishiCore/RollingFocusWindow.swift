import Foundation

/// A single clipped focus mark ready for rendering in the 6-hour rolling ribbon.
public struct FocusRibbonSegment: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case completed
        case interrupted
        case active
    }

    public let id: UUID
    public let sessionID: UUID
    public let taskID: UUID
    public let taskTitle: String
    public let clippedStart: Date
    public let clippedEnd: Date
    public let originalStart: Date
    public let originalEnd: Date
    public let actualSeconds: TimeInterval
    public let kind: Kind

    public init(
        id: UUID = UUID(),
        sessionID: UUID,
        taskID: UUID,
        taskTitle: String,
        clippedStart: Date,
        clippedEnd: Date,
        originalStart: Date,
        originalEnd: Date,
        actualSeconds: TimeInterval,
        kind: Kind
    ) {
        self.id = id
        self.sessionID = sessionID
        self.taskID = taskID
        self.taskTitle = taskTitle
        self.clippedStart = clippedStart
        self.clippedEnd = clippedEnd
        self.originalStart = originalStart
        self.originalEnd = originalEnd
        self.actualSeconds = max(0, actualSeconds)
        self.kind = kind
    }

    public var isLive: Bool {
        kind == .active
    }

    public var roundedActualMinutes: Int {
        max(1, Int((actualSeconds / 60.0).rounded()))
    }
}

/// Pure functions for projecting focus sessions onto a rolling time window ending at `now`.
public enum RollingFocusWindow {
    public static let defaultDuration: TimeInterval = 6 * 3600

    public static func bounds(
        endingAt now: Date,
        duration: TimeInterval = defaultDuration
    ) -> ClosedRange<Date> {
        let safeDuration = max(60, duration)
        return now.addingTimeInterval(-safeDuration)...now
    }

    /// Clips recorded sessions and an optional active session into `[now - duration, now]`.
    public static func segments(
        from sessions: [FocusSession],
        activeSession: ActiveSessionContext?,
        endingAt now: Date,
        duration: TimeInterval = defaultDuration
    ) -> [FocusRibbonSegment] {
        let window = bounds(endingAt: now, duration: duration)
        let windowStart = window.lowerBound
        var result: [FocusRibbonSegment] = []
        result.reserveCapacity(sessions.count + (activeSession == nil ? 0 : 1))

        for session in sessions {
            guard session.endedAt > windowStart, session.startedAt < now else {
                continue
            }
            let clippedStart = max(session.startedAt, windowStart)
            let clippedEnd = min(session.endedAt, now)
            guard clippedEnd > clippedStart else {
                continue
            }

            let kind: FocusRibbonSegment.Kind = switch session.outcome {
            case .completed: .completed
            case .interrupted: .interrupted
            }

            result.append(
                FocusRibbonSegment(
                    id: session.id,
                    sessionID: session.id,
                    taskID: session.taskID,
                    taskTitle: session.taskTitle,
                    clippedStart: clippedStart,
                    clippedEnd: clippedEnd,
                    originalStart: session.startedAt,
                    originalEnd: session.endedAt,
                    actualSeconds: session.actualSeconds,
                    kind: kind
                )
            )
        }

        if let active = activeSession, active.startedAt < now {
            let clippedStart = max(active.startedAt, windowStart)
            if now > clippedStart {
                result.append(
                    FocusRibbonSegment(
                        id: active.sessionID,
                        sessionID: active.sessionID,
                        taskID: active.taskID,
                        taskTitle: active.taskTitle,
                        clippedStart: clippedStart,
                        clippedEnd: now,
                        originalStart: active.startedAt,
                        originalEnd: now,
                        actualSeconds: active.elapsedActiveSeconds(at: now),
                        kind: .active
                    )
                )
            }
        }

        result.sort { lhs, rhs in
            if lhs.clippedStart != rhs.clippedStart {
                return lhs.clippedStart < rhs.clippedStart
            }
            return lhs.clippedEnd < rhs.clippedEnd
        }

        return result
    }

    /// Resolves a tapped or hovered timestamp to a segment, allowing a small hit tolerance.
    public static func segment(
        at date: Date,
        in segments: [FocusRibbonSegment],
        tolerance: TimeInterval = 180
    ) -> FocusRibbonSegment? {
        if let exact = segments.last(where: { $0.clippedStart <= date && date <= $0.clippedEnd }) {
            return exact
        }

        var nearest: (segment: FocusRibbonSegment, distance: TimeInterval)?
        for segment in segments {
            let distance: TimeInterval
            if date < segment.clippedStart {
                distance = segment.clippedStart.timeIntervalSince(date)
            } else {
                distance = date.timeIntervalSince(segment.clippedEnd)
            }
            if distance <= tolerance {
                if let current = nearest {
                    if distance < current.distance {
                        nearest = (segment, distance)
                    }
                } else {
                    nearest = (segment, distance)
                }
            }
        }

        return nearest?.segment
    }
}
