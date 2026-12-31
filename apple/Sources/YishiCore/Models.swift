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
        FocusText.compactMinutes(rawValue)
    }
}

/// Canonical importance presets mapped to continuous vertical radar scores (`0.0...1.0`).
public enum TaskImportancePreset: String, Codable, Sendable, Hashable, CaseIterable {
    case core
    case important
    case normal

    public var score: Double {
        switch self {
        case .core: 0.85
        case .important: 0.72
        case .normal: 0.24
        }
    }
}

/// A concrete unit of work that focus sessions bind to.
public struct TaskItem: Identifiable, Codable, Sendable, Hashable {
    public static let standardPomodoroMinutes: Int = 25
    public static let importanceThreshold: Double = 0.5

    public let id: UUID
    public var title: String
    public var estimatedPomodoros: Int?
    public var importanceScore: Double
    public var deadline: Date?
    public var isDueAllDay: Bool
    public var reminder: TaskReminder?
    public var notes: String?
    public var recurrence: TaskRecurrenceSchedule?
    public var recurrenceSeriesID: UUID?
    public var recurrencePredecessorID: UUID?
    var dailyOrderPosition: DailyTaskOrderPosition?
    public var userOverrideMinutes: Int?
    public var isCompleted: Bool
    public let createdAt: Date
    public var completedAt: Date?
    private var storedSteps: [TaskStep]?

    public var steps: [TaskStep] {
        get { storedSteps ?? [] }
        set { storedSteps = newValue.isEmpty ? nil : newValue }
    }

    public init(
        id: UUID = UUID(),
        title: String,
        estimatedPomodoros: Int? = nil,
        importanceScore: Double = TaskImportancePreset.important.score,
        deadline: Date? = nil,
        isDueAllDay: Bool = false,
        reminder: TaskReminder? = nil,
        userOverrideMinutes: Int? = nil,
        isCompleted: Bool = false,
        createdAt: Date = Date(),
        completedAt: Date? = nil,
        notes: String? = nil,
        recurrence: TaskRecurrenceSchedule? = nil,
        recurrenceSeriesID: UUID? = nil,
        recurrencePredecessorID: UUID? = nil,
        steps: [TaskStep] = []
    ) {
        self.id = id
        self.title = title
        self.estimatedPomodoros = estimatedPomodoros.flatMap { $0 > 0 ? $0 : nil }
        self.importanceScore = Self.clampedImportance(importanceScore)
        self.deadline = deadline
        self.isDueAllDay = deadline != nil && isDueAllDay
        self.reminder = deadline == nil ? nil : reminder
        self.userOverrideMinutes = userOverrideMinutes.flatMap { $0 > 0 ? $0 : nil }
        self.isCompleted = isCompleted || completedAt != nil
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.notes = notes
        self.recurrence = recurrence
        self.recurrenceSeriesID = recurrenceSeriesID
        self.recurrencePredecessorID = recurrencePredecessorID
        self.storedSteps = steps.isEmpty ? nil : steps.orderedSteps()
    }

    public var isImportant: Bool {
        importanceScore >= Self.importanceThreshold
    }

    public var importanceTier: TaskImportancePreset {
        if importanceScore >= 0.75 {
            return .core
        }
        if importanceScore >= Self.importanceThreshold {
            return .important
        }
        return .normal
    }

    public var estimatedMinutes: Int? {
        if let userOverrideMinutes {
            return userOverrideMinutes
        }
        return estimatedPomodoros.map { $0 * Self.standardPomodoroMinutes }
    }

    public static func clampedImportance(_ score: Double) -> Double {
        guard score.isFinite else { return TaskImportancePreset.important.score }
        return min(1.0, max(0.0, score))
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case estimatedPomodoros
        case importanceScore
        case deadline
        case isDueAllDay
        case reminder
        case userOverrideMinutes
        case isCompleted
        case createdAt
        case completedAt
        case notes
        case recurrence
        case recurrenceSeriesID
        case recurrencePredecessorID
        case storedSteps = "steps"
        case dailyOrderPosition
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.title = try container.decode(String.self, forKey: .title)
        let decodedPomodoros = try container.decodeIfPresent(Int.self, forKey: .estimatedPomodoros)
        self.estimatedPomodoros = decodedPomodoros.flatMap { $0 > 0 ? $0 : nil }
        let rawImportance = try container.decodeIfPresent(Double.self, forKey: .importanceScore)
            ?? TaskImportancePreset.important.score
        self.importanceScore = Self.clampedImportance(rawImportance)
        self.deadline = try container.decodeIfPresent(Date.self, forKey: .deadline)
        self.isDueAllDay = deadline != nil && (try? container.decode(Bool.self, forKey: .isDueAllDay)) == true
        if deadline != nil, container.contains(.reminder) {
            self.reminder = try? container.decode(TaskReminder.self, forKey: .reminder)
            if reminder == nil, (try? container.decodeNil(forKey: .reminder)) != true { decoder.reportDroppedValue() }
        }
        let decodedOverride = try container.decodeIfPresent(Int.self, forKey: .userOverrideMinutes)
        self.userOverrideMinutes = decodedOverride.flatMap { $0 > 0 ? $0 : nil }
        self.completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
        let decodedCompleted = try container.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        self.isCompleted = decodedCompleted || self.completedAt != nil
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.notes = try container.decodeIfPresent(String.self, forKey: .notes)
        self.recurrence = try container.decodeIfPresent(TaskRecurrenceSchedule.self, forKey: .recurrence)
        self.recurrenceSeriesID = try container.decodeIfPresent(UUID.self, forKey: .recurrenceSeriesID)
        self.recurrencePredecessorID = try container.decodeIfPresent(UUID.self, forKey: .recurrencePredecessorID)
        self.storedSteps = try container.decodeIfPresent([TaskStep].self, forKey: .storedSteps)?.orderedSteps()
        if storedSteps?.isEmpty == true { self.storedSteps = nil }
        self.dailyOrderPosition = try container.decodeIfPresent(DailyTaskOrderPosition.self, forKey: .dailyOrderPosition)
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
    public let queueID: UUID?
    public let queueItemID: UUID?
    /// Where the session was paused. A record from before this key has none, even when it was paused.
    public let pauses: [FocusPause]?

    public init(
        id: UUID = UUID(),
        taskID: UUID,
        taskTitle: String,
        startedAt: Date,
        endedAt: Date,
        plannedSeconds: TimeInterval,
        actualSeconds: TimeInterval,
        outcome: SessionOutcome,
        queueID: UUID? = nil,
        queueItemID: UUID? = nil,
        pauses: [FocusPause]? = nil
    ) {
        self.id = id
        self.taskID = taskID
        self.taskTitle = taskTitle
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.plannedSeconds = plannedSeconds
        self.actualSeconds = max(0, actualSeconds)
        self.outcome = outcome
        self.queueID = queueID
        self.queueItemID = queueItemID
        self.pauses = pauses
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
public enum PomodoroPhase: String, Codable, Sendable {
    case ready
    case focusing
    case paused
    case overrun
    case breakTime
    case breakOver
}

/// In-flight state for an active or paused focus session.
public struct ActiveSessionContext: Equatable, Sendable, Codable {
    public let sessionID: UUID
    public var taskID: UUID
    public var taskTitle: String
    public var queueID: UUID?
    public var queueItemID: UUID?
    public var queueName: String?
    public let startedAt: Date
    public let plannedSeconds: TimeInterval
    public var accumulatedActiveSeconds: TimeInterval
    public var lastResumedAt: Date?
    public var lastPausedAt: Date?
    /// The pauses that are over. A timer from before this key has none.
    var pauses: [FocusPause]?

    public init(
        sessionID: UUID = UUID(),
        taskID: UUID,
        taskTitle: String,
        queueID: UUID? = nil,
        queueItemID: UUID? = nil,
        queueName: String? = nil,
        startedAt: Date,
        plannedSeconds: TimeInterval,
        accumulatedActiveSeconds: TimeInterval = 0,
        lastResumedAt: Date? = nil,
        lastPausedAt: Date? = nil
    ) {
        self.sessionID = sessionID
        self.taskID = taskID
        self.taskTitle = taskTitle
        self.queueID = queueID
        self.queueItemID = queueItemID
        self.queueName = queueName
        self.startedAt = startedAt
        self.plannedSeconds = plannedSeconds
        self.accumulatedActiveSeconds = max(0, accumulatedActiveSeconds)
        self.lastResumedAt = lastResumedAt
        self.lastPausedAt = lastPausedAt
    }

    public var countdownEnd: Date? {
        lastResumedAt?.addingTimeInterval(plannedSeconds - accumulatedActiveSeconds)
    }

    /// Total active focus seconds accumulated up to `now`, excluding paused spans.
    public func elapsedActiveSeconds(at now: Date) -> TimeInterval {
        guard let lastResumedAt else {
            return accumulatedActiveSeconds
        }
        return accumulatedActiveSeconds + max(0, now.timeIntervalSince(lastResumedAt))
    }

    /// When the block's interval ends if it is read or stopped at `now`. A paused block ended at its pause.
    func intervalEnd(at now: Date) -> Date {
        lastResumedAt == nil ? lastPausedAt ?? startedAt.addingTimeInterval(accumulatedActiveSeconds) : now
    }

    /// The history record for a block that stops at `date`.
    func recorded(endingAt date: Date, outcome: SessionOutcome) -> FocusSession {
        FocusSession(
            id: sessionID, taskID: taskID, taskTitle: taskTitle, startedAt: startedAt,
            endedAt: max(intervalEnd(at: date), startedAt.addingTimeInterval(1)), plannedSeconds: plannedSeconds,
            actualSeconds: elapsedActiveSeconds(at: date), outcome: outcome, queueID: queueID, queueItemID: queueItemID,
            pauses: pauses
        )
    }
}

/// In-flight state for a short break between focus blocks.
public struct BreakContext: Codable, Equatable, Sendable {
    public let startedAt: Date
    public let durationSeconds: TimeInterval

    public let target: TimerTarget?
    public let sessionID: UUID
    public let taskTitle: String
    public var endsAt: Date { startedAt.addingTimeInterval(durationSeconds) }
    /// When Break over goes away and leaves no timer.
    var closesAt: Date { endsAt.addingTimeInterval(PomodoroEngine.breakOverSeconds) }

    init(startedAt: Date, durationSeconds: TimeInterval, target: TimerTarget?, sessionID: UUID, taskTitle: String) {
        self.startedAt = startedAt
        self.durationSeconds = max(1, durationSeconds)
        self.target = target
        self.sessionID = sessionID
        self.taskTitle = taskTitle
    }

    func phase(at now: Date) -> PomodoroPhase {
        if now >= closesAt { return .ready }
        return now >= startedAt && now < endsAt ? .breakTime : .breakOver
    }

    func ended(at date: Date) -> Self {
        guard date < endsAt else { return self }
        let start = min(startedAt, date)
        return Self(
            startedAt: start, durationSeconds: date.timeIntervalSince(start),
            target: target, sessionID: sessionID, taskTitle: taskTitle
        )
    }

    public func remainingSeconds(at now: Date) -> TimeInterval {
        let elapsed = max(0, now.timeIntervalSince(startedAt))
        return max(0, durationSeconds - elapsed)
    }
}

/// Visual pip state used under the active task title.
public struct EffortPip: Identifiable, Equatable, Sendable {
    public enum Kind: Codable, Equatable, Sendable {
        case completed
        case partial(actualSeconds: TimeInterval)
        case active
        case remaining
    }

    public let id: Int
    public let kind: Kind
    private let activeFillFraction: Double?

    public init(id: Int, kind: Kind, activeFillFraction: Double? = nil) {
        self.id = id
        self.kind = kind
        self.activeFillFraction = activeFillFraction
    }

    public var partialFillFraction: Double? {
        switch kind {
        case .partial(let seconds):
            min(seconds / (Double(TaskItem.standardPomodoroMinutes) * 60), 0.999)
        case .active:
            activeFillFraction
        case .completed, .remaining:
            nil
        }
    }

    /// A finished focus block and the time it happened.
    struct FinishedBlock {
        let id: UUID
        let startedAt: Date
        let endedAt: Date
        let kind: Kind
    }

    /// Orders finished blocks by when they ended, so a running dot keeps its place when its block ends.
    /// The start and the identifier settle equal times the same way on every device.
    static func inOrder(_ blocks: [FinishedBlock]) -> [Kind] {
        blocks.sorted {
            ($0.endedAt, $0.startedAt, $0.id.uuidString) < ($1.endedAt, $1.startedAt, $1.id.uuidString)
        }.map(\.kind)
    }

    /// The one dot order: finished blocks in time order, the running block, then the remaining estimate.
    static func project(
        finished: [Kind], isActive: Bool, estimated: Int, activeFillFraction: Double? = nil
    ) -> [Self] {
        var kinds = finished
        if isActive { kinds.append(.active) }
        kinds += Array(repeating: .remaining, count: max(0, estimated - kinds.count))
        return kinds.enumerated().map { index, kind in
            Self(id: index, kind: kind, activeFillFraction: kind == .active ? activeFillFraction : nil)
        }
    }
}

extension [EffortPip] {
    /// False while every dot is still an estimate.
    public var hasStarted: Bool { contains { $0.kind != .remaining } }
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
        FocusText.clock(seconds: totalSeconds, showHours: totalSeconds >= 3600)
    }
}
