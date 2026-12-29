import Foundation
import Testing
@testable import YishiCore

/// What the finished tasks say about a new one.
@MainActor
struct LearnedEstimateTests {
    private let now = Date(timeIntervalSince1970: 1_767_603_600)

    @Test(arguments: [(3, 50), (4, 50), (5, 50), (6, 33), (7, 35), (8, 36)])
    func oneVeryLongTaskDoesNotMoveTheEstimate(samples: Int, expected: Int) {
        let usual = (0..<(samples - 1)).map { (25 + Double($0) * 2, UUID?.none) }
        let estimate = estimate(after: usual + [(600, nil)])
        #expect(estimate.activeEstimateMinutes == expected)
        #expect(estimate.source == .historicalBaseline)
        #expect(estimate.sampleCount == samples)
    }

    @Test func fewerThanThreeSamplesKeepTheDefault() {
        let estimate = estimate(after: [(25, nil), (600, nil)])
        #expect(estimate.activeEstimateMinutes == 50)
        #expect(estimate.source == .defaultPrior)
    }

    @Test func totalsUnderFiveMinutesDoNotCount() {
        let accidental = estimate(after: [(0.1, nil), (0.1, nil), (4.9, nil)])
        #expect(accidental.activeEstimateMinutes == 50)
        #expect(accidental.source == .defaultPrior)
        #expect(accidental.sampleCount == 0)
        #expect(estimate(after: [(5, nil), (5, nil), (5, nil)]).sampleCount == 3)
    }

    @Test func aRepeatingSeriesCountsOnceWithItsMiddleValue() {
        let habit = UUID()
        let estimate = estimate(after: Array(repeating: (10.0, habit), count: 30) + Array(repeating: (120.0, nil), count: 5))
        #expect(estimate.sampleCount == 6)
        #expect(estimate.activeEstimateMinutes == 120)
        let (tasks, sessions) = history([(10, habit), (0.2, habit), (20, habit), (300, habit)])
        #expect(DurationEstimator.samples(from: tasks, sessionsByTask: Dictionary(grouping: sessions, by: \.taskID)) == [20])
    }

    @Test(arguments: [(3, 50), (4, 50), (5, 10), (6, 10), (10, 10)])
    func shortTasksReachTheirOwnValueFromTheFifth(samples: Int, expected: Int) {
        #expect(estimate(after: Array(repeating: (10, nil), count: samples)).activeEstimateMinutes == expected)
    }

    @Test func theOwnHistoryCountsFullyFromTheSixthTask() {
        #expect(estimate(after: Array(repeating: (30, nil), count: 10)).activeEstimateMinutes == 30)
        #expect(estimate(after: [25, 30, 35, 40, 45, 50].map { ($0, nil) }).activeEstimateMinutes == 45)
    }

    private func estimate(after done: [(Double, UUID?)]) -> DurationEstimate {
        let (tasks, sessions) = history(done)
        return DurationEstimator.estimate(for: TaskItem(title: "New", createdAt: now), allTasks: tasks, sessions: sessions)
    }

    private func history(_ done: [(Double, UUID?)]) -> (tasks: [TaskItem], sessions: [FocusSession]) {
        let tasks = done.map { _, series in
            TaskItem(title: "Done", isCompleted: true, createdAt: now, completedAt: now, recurrenceSeriesID: series)
        }
        let sessions = zip(tasks, done).map { task, done in
            FocusSession(
                taskID: task.id, taskTitle: task.title, startedAt: now, endedAt: now, plannedSeconds: 1_500,
                actualSeconds: done.0 * 60, outcome: .completed
            )
        }
        return (tasks, sessions)
    }
}
