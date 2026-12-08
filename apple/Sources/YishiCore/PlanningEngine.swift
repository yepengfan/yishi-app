import Foundation

/// Derived Eisenhower quadrant combining user importance (Y) and slack-computed urgency (X).
public enum EisenhowerQuadrant: String, Codable, Sendable, Hashable, CaseIterable {
    case q1 = "Q1"
    case q2 = "Q2"
    case q3 = "Q3"
    case q4 = "Q4"

    var rankPriority: Int {
        switch self {
        case .q1: 0
        case .q2: 1
        case .q3: 2
        case .q4: 3
        }
    }
}

/// Anti-slip slack state derived from available focus runway vs remaining estimated effort.
public enum SlackStatus: String, Codable, Sendable, Hashable {
    case overdue
    case guardRail
    case calm
    case noDeadline
}

/// Horizontal orientation of the 2D quadrant radar X-axis.
public enum RadarXAxisDirection: String, Codable, Sendable, Hashable {
    /// Cartesian: left = calm (Q2/Q4), right = urgent/red-line (Q1/Q3).
    case urgencyRightward
    /// Classic Covey: left = urgent/red-line (Q1/Q3), right = calm/more slack (Q2/Q4).
    case slackRightward
}

/// Complete deterministic planning evaluation for a single active task.
public struct PlannedTaskEvaluation: Identifiable, Equatable, Sendable {
    public var id: UUID { task.id }
    public let task: TaskItem
    public let rank: Int
    public let estimate: DurationEstimate
    public let availableFocusHours: Double?
    public let slackHours: Double?
    public let runwayRatio: Double?
    public let slackStatus: SlackStatus
    public let isUrgent: Bool
    public let quadrant: EisenhowerQuadrant
    public let urgencyScore: Double
    public let radarX: Double
    public let radarY: Double

    public init(
        task: TaskItem,
        rank: Int,
        estimate: DurationEstimate,
        availableFocusHours: Double?,
        slackHours: Double?,
        runwayRatio: Double?,
        slackStatus: SlackStatus,
        isUrgent: Bool,
        quadrant: EisenhowerQuadrant,
        urgencyScore: Double,
        radarX: Double,
        radarY: Double
    ) {
        self.task = task
        self.rank = rank
        self.estimate = estimate
        self.availableFocusHours = availableFocusHours
        self.slackHours = slackHours
        self.runwayRatio = runwayRatio
        self.slackStatus = slackStatus
        self.isUrgent = isUrgent
        self.quadrant = quadrant
        self.urgencyScore = urgencyScore
        self.radarX = radarX
        self.radarY = radarY
    }
}

/// Pure, deterministic anti-slip slack urgency and Next ranking engine.
public enum PlanningEngine {
    public static let defaultDailyFocusCapacityHours: Double = 4.0
    public static let urgencyGuardThreshold: Double = 0.63
    public static let importanceAxisY: Double = 0.50
    public static let defaultXAxisDirection: RadarXAxisDirection = .slackRightward
    public static let radarHorizontalPaddingRatio: Double = 0.085
    public static let radarVerticalPaddingRatio: Double = 0.11

    /// Single isolated helper mapping normalized urgency (`0 = calm`, `1 = overdue`) to radar X (`0...1`).
    public static func mapUrgencyToRadarX(
        _ urgencyPosition: Double,
        direction: RadarXAxisDirection = defaultXAxisDirection
    ) -> Double {
        let clamped = min(1.0, max(0.0, urgencyPosition))
        switch direction {
        case .urgencyRightward:
            return clamped
        case .slackRightward:
            return 1.0 - clamped
        }
    }

    /// Position of the dashed anti-slip guard line on the radar X-axis (`0...1`).
    public static func guardLineX(
        for direction: RadarXAxisDirection = defaultXAxisDirection
    ) -> Double {
        mapUrgencyToRadarX(urgencyGuardThreshold, direction: direction)
    }

    /// Projects a normalized X coordinate (`0...1`) into padded radar plot coordinates.
    public static func projectedX(
        for normalizedX: Double,
        width: Double,
        paddingX: Double
    ) -> Double {
        paddingX + normalizedX * max(0.0, width - paddingX * 2.0)
    }

    /// Projects a normalized Y coordinate (`0...1`) into padded radar plot coordinates.
    public static func projectedY(
        for normalizedY: Double,
        height: Double,
        paddingY: Double
    ) -> Double {
        paddingY + normalizedY * max(0.0, height - paddingY * 2.0)
    }

    /// Continuous, strictly non-decreasing conversion from calendar hours remaining to realistic focus hours.
    public static func availableFocusHours(
        hoursUntilDeadline: Double,
        dailyFocusCapacityHours: Double = defaultDailyFocusCapacityHours
    ) -> Double {
        let capacity = max(0.5, dailyFocusCapacityHours)
        guard hoursUntilDeadline > 0 else { return 0.0 }
        let kneeHours = 4.0
        let kneeFocusHours = min(kneeHours * 0.65, capacity * 0.5)
        if hoursUntilDeadline <= kneeHours {
            return hoursUntilDeadline * (kneeFocusHours / kneeHours)
        }
        if hoursUntilDeadline <= 24.0 {
            return kneeFocusHours + ((hoursUntilDeadline - kneeHours) / (24.0 - kneeHours)) * (capacity - kneeFocusHours)
        }
        return (hoursUntilDeadline / 24.0) * capacity
    }

    /// Evaluates and ranks all active (incomplete) tasks deterministically at `now`.
    public static func evaluate(
        tasks: [TaskItem],
        sessions: [FocusSession],
        now: Date,
        dailyFocusCapacityHours: Double = defaultDailyFocusCapacityHours,
        axisDirection: RadarXAxisDirection = defaultXAxisDirection
    ) -> [PlannedTaskEvaluation] {
        let activeTasks = tasks.filter { !$0.isCompleted && $0.completedAt == nil }
        let unranked = activeTasks.map { task in
            evaluateSingle(
                task: task,
                allTasks: tasks,
                sessions: sessions,
                now: now,
                dailyFocusCapacityHours: dailyFocusCapacityHours,
                axisDirection: axisDirection
            )
        }

        let sorted = unranked.sorted(by: ranksBefore)
        return sorted.enumerated().map { index, item in
            PlannedTaskEvaluation(
                task: item.task,
                rank: index + 1,
                estimate: item.estimate,
                availableFocusHours: item.availableFocusHours,
                slackHours: item.slackHours,
                runwayRatio: item.runwayRatio,
                slackStatus: item.slackStatus,
                isUrgent: item.isUrgent,
                quadrant: item.quadrant,
                urgencyScore: item.urgencyScore,
                radarX: item.radarX,
                radarY: item.radarY
            )
        }
    }

    /// Evaluates a single task (also used for live preview in Add/Edit Task sheets).
    public static func evaluateSingle(
        task: TaskItem,
        allTasks: [TaskItem],
        sessions: [FocusSession],
        now: Date,
        dailyFocusCapacityHours: Double = defaultDailyFocusCapacityHours,
        axisDirection: RadarXAxisDirection = defaultXAxisDirection
    ) -> PlannedTaskEvaluation {
        let capacity = max(0.5, dailyFocusCapacityHours)
        let estimate = DurationEstimator.estimate(for: task, allTasks: allTasks, sessions: sessions)
        let spread = deterministicSpread(for: task.id)
        let radarY = min(1.0, max(0.0, 1.0 - task.importanceScore))

        let slackResult = computeSlack(
            deadline: task.deadline,
            remainingMinutes: estimate.remainingMinutes,
            now: now,
            dailyFocusCapacityHours: capacity,
            spread: spread
        )

        let quadrant: EisenhowerQuadrant
        switch (task.isImportant, slackResult.isUrgent) {
        case (true, true): quadrant = .q1
        case (true, false): quadrant = .q2
        case (false, true): quadrant = .q3
        case (false, false): quadrant = .q4
        }

        let radarX = mapUrgencyToRadarX(slackResult.urgencyPosition, direction: axisDirection)

        return PlannedTaskEvaluation(
            task: task,
            rank: 0,
            estimate: estimate,
            availableFocusHours: slackResult.availableFocusHours,
            slackHours: slackResult.slackHours,
            runwayRatio: slackResult.runwayRatio,
            slackStatus: slackResult.status,
            isUrgent: slackResult.isUrgent,
            quadrant: quadrant,
            urgencyScore: slackResult.urgencyPosition,
            radarX: radarX,
            radarY: radarY
        )
    }

    // MARK: - Slack Math

    private struct SlackComputation {
        let availableFocusHours: Double?
        let slackHours: Double?
        let runwayRatio: Double?
        let status: SlackStatus
        let isUrgent: Bool
        let urgencyPosition: Double
    }

    private static func computeSlack(
        deadline: Date?,
        remainingMinutes: Double,
        now: Date,
        dailyFocusCapacityHours: Double,
        spread: Double
    ) -> SlackComputation {
        guard let deadline else {
            return SlackComputation(
                availableFocusHours: nil,
                slackHours: nil,
                runwayRatio: nil,
                status: .noDeadline,
                isUrgent: false,
                urgencyPosition: 0.12 + spread * 0.12
            )
        }

        let timeUntilSeconds = deadline.timeIntervalSince(now)
        let hoursUntil = timeUntilSeconds / 3600.0
        let remainingHours = max(0.0, remainingMinutes / 60.0)

        let availableHours = availableFocusHours(
            hoursUntilDeadline: hoursUntil,
            dailyFocusCapacityHours: dailyFocusCapacityHours
        )

        let slackHours = availableHours - remainingHours
        let runwayRatio = availableHours / max(remainingHours, 0.25)

        if timeUntilSeconds <= 0 {
            return SlackComputation(
                availableFocusHours: availableHours,
                slackHours: slackHours,
                runwayRatio: runwayRatio,
                status: .overdue,
                isUrgent: true,
                urgencyPosition: 0.94 + spread * 0.02
            )
        }

        if runwayRatio <= 2.0 || slackHours <= 2.0 {
            let runwayPressure = clamp((2.0 - runwayRatio) / 2.0, min: 0.0, max: 1.0)
            let slackPressure = clamp((2.0 - slackHours) / 4.0, min: 0.0, max: 1.0)
            let pressure = max(runwayPressure, slackPressure)
            let urgencyPosition = 0.65 + pressure * 0.26 + spread * 0.02
            return SlackComputation(
                availableFocusHours: availableHours,
                slackHours: slackHours,
                runwayRatio: runwayRatio,
                status: .guardRail,
                isUrgent: true,
                urgencyPosition: urgencyPosition
            )
        }

        let slackTightness = clamp(
            1.0 - log2(1.0 + max(0.0, slackHours - 2.0)) / log2(1.0 + 26.0),
            min: 0.0,
            max: 1.0
        )
        let runwayTightness = clamp(
            1.0 - log2(1.0 + max(0.0, runwayRatio - 2.0)) / log2(1.0 + 18.0),
            min: 0.0,
            max: 1.0
        )
        let tightness = max(slackTightness, runwayTightness)
        let urgencyPosition = 0.16 + tightness * 0.40 + spread * 0.02

        return SlackComputation(
            availableFocusHours: availableHours,
            slackHours: slackHours,
            runwayRatio: runwayRatio,
            status: .calm,
            isUrgent: false,
            urgencyPosition: urgencyPosition
        )
    }

    // MARK: - Anti-Slip Comparator

    private static func ranksBefore(
        _ lhs: PlannedTaskEvaluation,
        _ rhs: PlannedTaskEvaluation
    ) -> Bool {
        if lhs.quadrant.rankPriority != rhs.quadrant.rankPriority {
            return lhs.quadrant.rankPriority < rhs.quadrant.rankPriority
        }

        let intraQuadrant: Bool?
        switch lhs.quadrant {
        case .q1, .q3:
            intraQuadrant = compareUrgent(lhs, rhs)
        case .q2:
            intraQuadrant = compareQ2(lhs, rhs)
        case .q4:
            intraQuadrant = compareQ4(lhs, rhs)
        }
        if let decision = intraQuadrant {
            return decision
        }

        if lhs.task.createdAt != rhs.task.createdAt {
            return lhs.task.createdAt < rhs.task.createdAt
        }
        return lhs.task.id.uuidString < rhs.task.id.uuidString
    }

    private static func compareUrgent(
        _ lhs: PlannedTaskEvaluation,
        _ rhs: PlannedTaskEvaluation
    ) -> Bool? {
        if lhs.slackStatus != rhs.slackStatus {
            return lhs.slackStatus == .overdue
        }
        if let lhsSlack = lhs.slackHours, let rhsSlack = rhs.slackHours,
           abs(lhsSlack - rhsSlack) > 0.0001 {
            return lhsSlack < rhsSlack
        }
        if abs(lhs.urgencyScore - rhs.urgencyScore) > 0.0001 {
            return lhs.urgencyScore > rhs.urgencyScore
        }
        if abs(lhs.task.importanceScore - rhs.task.importanceScore) > 0.0001 {
            return lhs.task.importanceScore > rhs.task.importanceScore
        }
        return nil
    }

    private static func compareQ2(
        _ lhs: PlannedTaskEvaluation,
        _ rhs: PlannedTaskEvaluation
    ) -> Bool? {
        let lhsScore = lhs.task.importanceScore * 0.6 + lhs.urgencyScore * 0.4
        let rhsScore = rhs.task.importanceScore * 0.6 + rhs.urgencyScore * 0.4
        if abs(lhsScore - rhsScore) > 0.0001 {
            return lhsScore > rhsScore
        }
        if abs(lhs.urgencyScore - rhs.urgencyScore) > 0.0001 {
            return lhs.urgencyScore > rhs.urgencyScore
        }
        if abs(lhs.task.importanceScore - rhs.task.importanceScore) > 0.0001 {
            return lhs.task.importanceScore > rhs.task.importanceScore
        }
        return nil
    }

    private static func compareQ4(
        _ lhs: PlannedTaskEvaluation,
        _ rhs: PlannedTaskEvaluation
    ) -> Bool? {
        if abs(lhs.task.importanceScore - rhs.task.importanceScore) > 0.0001 {
            return lhs.task.importanceScore > rhs.task.importanceScore
        }
        if abs(lhs.urgencyScore - rhs.urgencyScore) > 0.0001 {
            return lhs.urgencyScore > rhs.urgencyScore
        }
        return nil
    }

    /// Stable, process-independent spread in `0.0...1.0` derived from UUID bytes.
    private static func deterministicSpread(for id: UUID) -> Double {
        let bytes = withUnsafeBytes(of: id.uuid) { Array($0) }
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in bytes {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return Double(hash % 10_000) / 10_000.0
    }

    private static func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        Swift.min(upper, Swift.max(lower, value))
    }
}
