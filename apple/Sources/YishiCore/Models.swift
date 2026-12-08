import Foundation

/// Outcome recorded when a focus session ends.
public enum SessionOutcome: String, Codable, Sendable, Hashable, CaseIterable {
    case completed
    case interrupted
}

/// Selectable Pomodoro focus duration presets.
public enum FocusPreset: Int, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case short = 15
    case classic = 25
    case deep = 45

    public var id: Int { rawValue }

    public var minutes: Int { rawValue }

    public var seconds: TimeInterval {
        TimeInterval(rawValue * 60)
    }

    public var label: String {
        "\(rawValue)m"
    }
}

/// A concrete unit of work that focus sessions bind to.
public struct TaskItem: Identifiable, Codable, Sendable, Hashable {
    public static let standardPomodoroMinutes: Int = 25

    public let id: UUID
    public var title: String
    public var estimatedPomodoros: Int?
    public var isCompleted: Bool
    public let createdAt: Date
    public var completedAt: Date?

    public init(
        id: UUID = UUID(),
        title: String,
        estimatedPomodoros: Int? = nil,
        isCompleted: Bool = false,
        createdAt: Date = Date(),
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.estimatedPomodoros = estimatedPomodoros.flatMap { $0 > 0 ? $0 : nil }
        self.isCompleted = isCompleted
        self.createdAt = createdAt
        self.completedAt = completedAt
    }

    public var estimatedMinutes: Int? {
        estimatedPomodoros.map { $0 * Self.standardPomodoroMinutes }
    }
}

/// Ground-truth record of a completed or interrupted focus session.
public struct FocusSession: Identifiable, Codable, Sendable, Hashable {
    public let id: UUID
    public let taskID: UUID
    public let taskTitle: String
    public let startedAt: Date
    public let endedAt: Date
    public let plannedSeconds: TimeInterval
    public let actualSeconds: TimeInterval
    public let outcome: SessionOutcome

    public init(
        id: UUID = UUID(),
        taskID: UUID,
        taskTitle: String,
        startedAt: Date,
        endedAt: Date,
        plannedSeconds: TimeInterval,
        actualSeconds: TimeInterval,
        outcome: SessionOutcome
    ) {
        self.id = id
        self.taskID = taskID
        self.taskTitle = taskTitle
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.plannedSeconds = plannedSeconds
        self.actualSeconds = max(0, actualSeconds)
        self.outcome = outcome
    }

    public var actualMinutes: Double {
        actualSeconds / 60.0
    }

    public var roundedActualMinutes: Int {
        Int((actualSeconds / 60.0).rounded())
    }

    public var plannedMinutes: Int {
        Int((plannedSeconds / 60.0).rounded())
    }
}

/// Active timer lifecycle phase.
public enum PomodoroPhase: Equatable, Sendable {
    case ready
    case focusing
    case paused
    case overrun
    case breakTime
}

/// In-flight state for an active or paused focus session.
public struct ActiveSessionContext: Equatable, Sendable, Codable {
    public let sessionID: UUID
    public var taskID: UUID
    public var taskTitle: String
    public let startedAt: Date
    public let plannedSeconds: TimeInterval
    public var accumulatedActiveSeconds: TimeInterval
    public var lastResumedAt: Date?

    public init(
        sessionID: UUID = UUID(),
        taskID: UUID,
        taskTitle: String,
        startedAt: Date,
        plannedSeconds: TimeInterval,
        accumulatedActiveSeconds: TimeInterval = 0,
        lastResumedAt: Date? = nil
    ) {
        self.sessionID = sessionID
        self.taskID = taskID
        self.taskTitle = taskTitle
        self.startedAt = startedAt
        self.plannedSeconds = plannedSeconds
        self.accumulatedActiveSeconds = max(0, accumulatedActiveSeconds)
        self.lastResumedAt = lastResumedAt
    }

    /// Total active focus seconds accumulated up to `now`, excluding paused spans.
    public func elapsedActiveSeconds(at now: Date) -> TimeInterval {
        guard let lastResumedAt else {
            return accumulatedActiveSeconds
        }
        return accumulatedActiveSeconds + max(0, now.timeIntervalSince(lastResumedAt))
    }
}

/// In-flight state for a short break between focus blocks.
public struct BreakContext: Equatable, Sendable {
    public static let defaultDurationSeconds: TimeInterval = 5 * 60

    public let startedAt: Date
    public let durationSeconds: TimeInterval

    public init(startedAt: Date, durationSeconds: TimeInterval = defaultDurationSeconds) {
        self.startedAt = startedAt
        self.durationSeconds = max(1, durationSeconds)
    }

    public func remainingSeconds(at now: Date) -> TimeInterval {
        let elapsed = max(0, now.timeIntervalSince(startedAt))
        return max(0, durationSeconds - elapsed)
    }
}

/// Visual pip state used under the active task title.
public struct EffortPip: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case completed
        case active
        case remaining
    }

    public let id: Int
    public let kind: Kind

    public init(id: Int, kind: Kind) {
        self.id = id
        self.kind = kind
    }
}

/// Formatted countdown or overrun duration string (`MM:SS`, or `H:MM:SS` at >= 1 hour).
public enum TimerFormatter {
    public static func formatCountdown(remainingSeconds: TimeInterval) -> String {
        let wholeSeconds = max(0, Int(ceil(remainingSeconds)))
        return formatDuration(totalSeconds: wholeSeconds)
    }

    public static func formatOverrun(overrunSeconds: TimeInterval) -> String {
        let wholeSeconds = max(0, Int(floor(overrunSeconds)))
        return formatDuration(totalSeconds: wholeSeconds)
    }

    private static func formatDuration(totalSeconds: Int) -> String {
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        let minuteString = minutes < 10 ? "0\(minutes)" : "\(minutes)"
        let secondString = seconds < 10 ? "0\(seconds)" : "\(seconds)"
        if hours > 0 {
            return "\(hours):\(minuteString):\(secondString)"
        }
        return "\(minuteString):\(secondString)"
    }
}
