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
/// 2. P50/P80 of the samples from completed tasks mixed with the default prior (`.historicalBaseline`, >= 3 samples)
/// 3. Task planned Pomodoro duration or clean default prior (`50m`, `.defaultPrior`)
public enum DurationEstimator {
    public static let defaultPriorMinutes: Int = 50
    public static let minimumHistoricalSamples: Int = 3
    public static let minimumEstimateMinutes: Int = 5
    /// A completed task with less recorded focus says nothing about the work it needed.
    static let minimumSampleMinutes: Double = 5
    /// How many samples the default prior counts for. With three, one very long task never sets the P80.
    static let priorSampleWeight: Int = 3
    /// The least work left on an open task, unless its whole estimate is shorter.
    static let minimumRemainingMinutes = Double(TaskItem.standardPomodoroMinutes)

    public static func estimate(
        for task: TaskItem,
        allTasks: [TaskItem],
        sessions: [FocusSession]
    ) -> DurationEstimate {
        let actualSpentMinutes = totalRecordedMinutes(for: task.id, in: sessions)
        let historicalDurations = completedTaskDurationsMinutes(allTasks: allTasks, sessions: sessions)
        let sampleCount = historicalDurations.count

        if let overrideMinutes = task.userOverrideMinutes, overrideMinutes > 0 {
            return DurationEstimate(
                p50Minutes: overrideMinutes,
                p80Minutes: overrideMinutes,
                activeEstimateMinutes: overrideMinutes,
                actualSpentMinutes: actualSpentMinutes,
                remainingMinutes: remainingMinutes(estimate: overrideMinutes, spent: actualSpentMinutes),
                source: .userOverride,
                sampleCount: sampleCount
            )
        }

        if sampleCount >= minimumHistoricalSamples {
            let prior = Array(repeating: Double(defaultPriorMinutes), count: priorSampleWeight)
            let sorted = (historicalDurations + prior).sorted()
            let p50 = max(minimumEstimateMinutes, Int(percentile(sorted, quantile: 0.50).rounded()))
            let p80 = max(p50, Int(percentile(sorted, quantile: 0.80).rounded()))
            return DurationEstimate(
                p50Minutes: p50,
                p80Minutes: p80,
                activeEstimateMinutes: p80,
                actualSpentMinutes: actualSpentMinutes,
                remainingMinutes: remainingMinutes(estimate: p80, spent: actualSpentMinutes),
                source: .historicalBaseline,
                sampleCount: sampleCount
            )
        }

        let priorMinutes = task.estimatedPomodoros.map { $0 * TaskItem.standardPomodoroMinutes }
            ?? defaultPriorMinutes
        return DurationEstimate(
            p50Minutes: priorMinutes,
            p80Minutes: priorMinutes,
            activeEstimateMinutes: priorMinutes,
            actualSpentMinutes: actualSpentMinutes,
            remainingMinutes: remainingMinutes(estimate: priorMinutes, spent: actualSpentMinutes),
            source: .defaultPrior,
            sampleCount: sampleCount
        )
    }

    /// One sample for each completed task, and one for all occurrences of a repeating task.
    public static func completedTaskDurationsMinutes(
        allTasks: [TaskItem],
        sessions: [FocusSession]
    ) -> [Double] {
        var secondsByTask: [UUID: TimeInterval] = [:]
        for session in sessions {
            secondsByTask[session.taskID, default: 0] += session.actualSeconds
        }

        var samples: [Double] = []
        var occurrencesBySeries: [UUID: [Double]] = [:]
        for task in allTasks where !task.isOpenForPlanning {
            let minutes = (secondsByTask[task.id] ?? 0) / 60.0
            guard minutes >= minimumSampleMinutes else { continue }
            if let series = task.recurrenceSeriesID {
                occurrencesBySeries[series, default: []].append(minutes)
            } else {
                samples.append(minutes)
            }
        }
        return samples + occurrencesBySeries.values.map { percentile($0.sorted(), quantile: 0.50) }
    }

    /// An open task always has work left, also after its estimate is used up.
    private static func remainingMinutes(estimate: Int, spent: Double) -> Double {
        max(Double(estimate) - spent, min(minimumRemainingMinutes, Double(estimate)))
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
