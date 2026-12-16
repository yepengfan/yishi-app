import Foundation

/// Provenance of the active duration estimate for a task.
public enum EstimateSource: String, Codable, Sendable, Hashable {
    case userOverride
    case historicalBaseline
    case defaultPrior
}

/// Structured duration estimate produced by the local statistical baseline (`baseline_v0`).
public struct DurationEstimate: Codable, Equatable, Sendable {
    public let p50Minutes: Int
    public let p80Minutes: Int
    public let activeEstimateMinutes: Int
    public let actualSpentMinutes: Double
    public let remainingMinutes: Double
    public let source: EstimateSource
    public let sampleCount: Int

    public init(
        p50Minutes: Int,
        p80Minutes: Int,
        activeEstimateMinutes: Int,
        actualSpentMinutes: Double,
        remainingMinutes: Double,
        source: EstimateSource,
        sampleCount: Int
    ) {
        self.p50Minutes = p50Minutes
        self.p80Minutes = p80Minutes
        self.activeEstimateMinutes = activeEstimateMinutes
        self.actualSpentMinutes = actualSpentMinutes
        self.remainingMinutes = remainingMinutes
        self.source = source
        self.sampleCount = sampleCount
    }
}

/// Pure, deterministic local statistical estimator (`baseline_v0`).
///
/// Precedence:
/// 1. `userOverrideMinutes` (`.userOverride`)
/// 2. Historical P50/P80 from completed tasks with recorded actual focus duration (`.historicalBaseline`, >= 3 samples)
/// 3. Task planned Pomodoro duration or clean default prior (`50m`, `.defaultPrior`)
public enum DurationEstimator {
    public static let defaultPriorMinutes: Int = 50
    public static let minimumHistoricalSamples: Int = 3
    public static let minimumEstimateMinutes: Int = 5

    public static func estimate(
        for task: TaskItem,
        allTasks: [TaskItem],
        sessions: [FocusSession]
    ) -> DurationEstimate {
        let actualSpentMinutes = totalRecordedMinutes(for: task.id, in: sessions)
        let historicalDurations = completedTaskDurationsMinutes(allTasks: allTasks, sessions: sessions)
        let sampleCount = historicalDurations.count

        if let overrideMinutes = task.userOverrideMinutes, overrideMinutes > 0 {
            let remaining = max(0.0, Double(overrideMinutes) - actualSpentMinutes)
            return DurationEstimate(
                p50Minutes: overrideMinutes,
                p80Minutes: overrideMinutes,
                activeEstimateMinutes: overrideMinutes,
                actualSpentMinutes: actualSpentMinutes,
                remainingMinutes: remaining,
                source: .userOverride,
                sampleCount: sampleCount
            )
        }

        if sampleCount >= minimumHistoricalSamples {
            let sorted = historicalDurations.sorted()
            let p50 = max(minimumEstimateMinutes, Int(percentile(sorted, quantile: 0.50).rounded()))
            let p80 = max(p50, Int(percentile(sorted, quantile: 0.80).rounded()))
            let remaining = max(0.0, Double(p80) - actualSpentMinutes)
            return DurationEstimate(
                p50Minutes: p50,
                p80Minutes: p80,
                activeEstimateMinutes: p80,
                actualSpentMinutes: actualSpentMinutes,
                remainingMinutes: remaining,
                source: .historicalBaseline,
                sampleCount: sampleCount
            )
        }

        let priorMinutes = task.estimatedPomodoros.map { $0 * TaskItem.standardPomodoroMinutes }
            ?? defaultPriorMinutes
        let remaining = max(0.0, Double(priorMinutes) - actualSpentMinutes)
        return DurationEstimate(
            p50Minutes: priorMinutes,
            p80Minutes: priorMinutes,
            activeEstimateMinutes: priorMinutes,
            actualSpentMinutes: actualSpentMinutes,
            remainingMinutes: remaining,
            source: .defaultPrior,
            sampleCount: sampleCount
        )
    }

    public static func completedTaskDurationsMinutes(
        allTasks: [TaskItem],
        sessions: [FocusSession]
    ) -> [Double] {
        var secondsByTask: [UUID: TimeInterval] = [:]
        for session in sessions where session.actualSeconds > 0 {
            secondsByTask[session.taskID, default: 0] += session.actualSeconds
        }

        return allTasks.compactMap { task in
            guard task.isCompleted || task.completedAt != nil else { return nil }
            guard let seconds = secondsByTask[task.id], seconds > 0 else { return nil }
            return seconds / 60.0
        }
    }

    private static func totalRecordedMinutes(for taskID: UUID, in sessions: [FocusSession]) -> Double {
        let totalSeconds = sessions.reduce(into: 0.0) { total, session in
            if session.taskID == taskID {
                total += session.actualSeconds
            }
        }
        return totalSeconds / 60.0
    }

    /// Deterministic linear-interpolated percentile over a non-empty sorted array.
    private static func percentile(_ sorted: [Double], quantile: Double) -> Double {
        guard !sorted.isEmpty else { return Double(defaultPriorMinutes) }
        if sorted.count == 1 { return sorted[0] }
        let clamped = min(1.0, max(0.0, quantile))
        let position = clamped * Double(sorted.count - 1)
        let lowerIndex = Int(floor(position))
        let upperIndex = Int(ceil(position))
        if lowerIndex == upperIndex {
            return sorted[lowerIndex]
        }
        let weight = position - Double(lowerIndex)
        return sorted[lowerIndex] + (sorted[upperIndex] - sorted[lowerIndex]) * weight
    }
}
