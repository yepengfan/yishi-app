import Foundation
import Testing
@testable import YishiCore

/// What the finished tasks say about a new one.
@MainActor
struct LearnedEstimateTests {
    private let now = Date(timeIntervalSince1970: 1_767_603_600)

    @Test(arguments: [
        ([25, 600], 50, 0), ([25, 30, 600], 50, 3), ([25, 27, 29, 600], 50, 4), ([25, 27, 29, 31, 600], 50, 5),
        ([25, 27, 29, 31, 33, 600], 50, 6), ([25, 27, 29, 31, 33, 35, 37, 600], 50, 8)
    ] as [([Double], Int, Int)])
    func oneVeryLongTaskDoesNotMoveTheEstimate(minutes: [Double], expected: Int, samples: Int) {
        let estimate = estimate(after: minutes.map { ($0, nil) })
        #expect(estimate.activeEstimateMinutes == expected)
        #expect(estimate.source == (samples == 0 ? .defaultPrior : .historicalBaseline))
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
        #expect(DurationEstimator.completedTaskDurationsMinutes(allTasks: tasks, sessions: sessions) == [20])
    }

    @Test func manyShortTasksReachTheirOwnValue() {
        let short = Array(repeating: (10.0, UUID?.none), count: 13)
        #expect(estimate(after: Array(short.prefix(3))).activeEstimateMinutes == 50)
        #expect(estimate(after: short).activeEstimateMinutes == 10)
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
