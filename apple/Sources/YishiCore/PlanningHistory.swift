import Foundation

/// The recorded focus and the learned estimate, read once and shared by the ranking, the
/// estimates, the effort dots and the task that stands first.
struct PlanningHistory: Sendable {
    /// Each task's sessions, in stored order.
    private let sessionsByTask: [UUID: [FocusSession]]
    /// The blocks on tasks that recorded any time, the latest end last. Blocks on queue items are not in it.
    let taskBlocks: [FocusSession]
    private let sampleCount: Int
    private let learned: (p50: Int, p80: Int)?

    init(tasks: [TaskItem], sessions: [FocusSession]) {
        sessionsByTask = Dictionary(grouping: sessions, by: \.taskID)
        taskBlocks = sessions.filter { $0.queueID == nil && $0.actualSeconds > 0 }
            .sorted { ($0.endedAt, $0.id.uuidString) < ($1.endedAt, $1.id.uuidString) }
        let samples = DurationEstimator.samples(from: tasks, sessionsByTask: sessionsByTask)
        sampleCount = samples.count
        learned = DurationEstimator.learnedMinutes(from: samples)
    }

    func sessions(for taskID: UUID) -> [FocusSession] { sessionsByTask[taskID] ?? [] }

    func estimate(for task: TaskItem) -> DurationEstimate {
        let planned: (p50: Int, p80: Int)
        let source: EstimateSource
        if let minutes = task.userOverrideMinutes, minutes > 0 {
            planned = (minutes, minutes)
            source = .userOverride
        } else if let learned {
            planned = learned
            source = .historicalBaseline
        } else {
            let minutes = task.estimatedPomodoros.map { $0 * TaskItem.standardPomodoroMinutes }
                ?? DurationEstimator.defaultPriorMinutes
            planned = (minutes, minutes)
            source = .defaultPrior
        }
        let spent = DurationEstimator.recordedMinutes(sessions(for: task.id))
        return DurationEstimate(
            p50Minutes: planned.p50, p80Minutes: planned.p80, activeEstimateMinutes: planned.p80,
            actualSpentMinutes: spent, remainingMinutes: DurationEstimator.remainingMinutes(estimate: planned.p80, spent: spent),
            source: source, sampleCount: sampleCount
        )
    }
}
