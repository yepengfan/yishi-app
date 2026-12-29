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
/// 2. P50/P80 of the samples from completed tasks, filled up to six with the default prior (`.historicalBaseline`, >= 3 samples)
/// 3. Task planned Pomodoro duration or clean default prior (`50m`, `.defaultPrior`)
public enum DurationEstimator {
    public static let defaultPriorMinutes: Int = 50
    public static let minimumHistoricalSamples: Int = 3
    public static let minimumEstimateMinutes: Int = 5
    /// A completed task with less recorded focus says nothing about the work it needed.
    static let minimumSampleMinutes: Double = 5
    /// The default prior fills a shorter history up to this many samples. One of six samples cannot set the P80 alone.
    static let fullHistorySamples: Int = 6
    /// The least work left on an open task, unless its whole estimate is shorter.
    static let minimumRemainingMinutes = Double(TaskItem.standardPomodoroMinutes)

    public static func estimate(
        for task: TaskItem,
        allTasks: [TaskItem],
        sessions: [FocusSession]
    ) -> DurationEstimate {
        PlanningHistory(tasks: allTasks, sessions: sessions).estimate(for: task)
    }

    /// One sample for each completed task, and one for all occurrences of a repeating task.
    static func samples(from tasks: [TaskItem], sessionsByTask: [UUID: [FocusSession]]) -> [Double] {
        var samples: [Double] = []
        var occurrencesBySeries: [UUID: [Double]] = [:]
        for task in tasks where !task.isOpenForPlanning {
            let minutes = recordedMinutes(sessionsByTask[task.id] ?? [])
            guard minutes >= minimumSampleMinutes else { continue }
            if let series = task.recurrenceSeriesID {
                occurrencesBySeries[series, default: []].append(minutes)
            } else {
                samples.append(minutes)
            }
        }
        return samples + occurrencesBySeries.values.map { percentile($0.sorted(), quantile: 0.50) }
    }

    static func learnedMinutes(from samples: [Double]) -> (p50: Int, p80: Int)? {
        guard samples.count >= minimumHistoricalSamples else { return nil }
        let prior = Array(repeating: Double(defaultPriorMinutes), count: max(0, fullHistorySamples - samples.count))
        let sorted = (samples + prior).sorted()
        let p50 = max(minimumEstimateMinutes, Int(percentile(sorted, quantile: 0.50).rounded()))
        return (p50, max(p50, Int(percentile(sorted, quantile: 0.80).rounded())))
    }

    /// An open task always has work left, also after its estimate is used up.
    static func remainingMinutes(estimate: Int, spent: Double) -> Double {
        max(Double(estimate) - spent, min(minimumRemainingMinutes, Double(estimate)))
    }

    static func recordedMinutes(_ sessions: [FocusSession]) -> Double {
        sessions.reduce(0) { $0 + $1.actualSeconds } / 60.0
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
