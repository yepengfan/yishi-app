import Foundation
import Observation
import Testing
@testable import YishiCore

/// One shared read of the history gives the results of the version that read it again for every task.
@MainActor
struct PlanningHistoryTests {
    private let now = Date(timeIntervalSince1970: 1_767_603_600)

    @Test(arguments: [UInt64](1...6))
    func sharedHistoryGivesTheEarlierResults(seed: UInt64) throws {
        let (tasks, sessions) = generated(seed: seed)
        let plan = PlanningEngine.evaluate(tasks: tasks, sessions: sessions, now: now)
        #expect(plan.count == 120)
        var compared = 0
        for item in plan {
            let earlier = PerTaskRanking(tasks: tasks, sessions: sessions, now: now).result(for: item.task)
            #expect(item.estimate.activeEstimateMinutes == earlier.estimate)
            #expect(item.estimate.p50Minutes == earlier.p50)
            #expect(item.estimate.actualSpentMinutes == earlier.spent)
            #expect(item.estimate.source == earlier.source)
            #expect(item.estimate.sampleCount == earlier.samples)
            // Rule 4 changes the work left when less than one block of the estimate is left.
            guard earlier.remaining >= 25 else { continue }
            compared += 1
            #expect(item.estimate.remainingMinutes == earlier.remaining)
            #expect(item.slackHours == earlier.slack)
            #expect(item.slackStatus == earlier.status)
            #expect(abs(item.radarX - earlier.radarX) < 1e-12)
        }
        #expect(compared > 60)
        // Urgent tasks with a different slack keep the order they had.
        for quadrant in [EisenhowerQuadrant.q1, .q3] {
            let slack = plan.filter { $0.quadrant == quadrant && $0.slackStatus == .guardRail }.compactMap(\.slackHours)
            #expect(slack.count > 2)
            #expect(slack == slack.sorted())
        }
        #expect(plan.map(\.quadrant.rankPriority) == plan.map(\.quadrant.rankPriority).sorted())
    }

    @Test(arguments: [UInt64](1...3))
    func effortDotsMatchAReadForEachTask(seed: UInt64) {
        let (tasks, sessions) = generated(seed: seed)
        let engine = engine(tasks, sessions)
        for task in tasks {
            let finished = EffortPip.inOrder(sessions.filter { $0.taskID == task.id }.compactMap { session in
                guard session.outcome == .completed || session.actualSeconds >= 60 else { return nil }
                return .init(
                    id: session.id, startedAt: session.startedAt, endedAt: session.endedAt,
                    kind: session.outcome == .completed ? .completed : .partial(actualSeconds: session.actualSeconds)
                )
            })
            let minutes = PerTaskRanking(tasks: tasks, sessions: sessions, now: now).result(for: task).estimate
            let slots = max(1, Int((Double(minutes) / 25).rounded()))
            #expect(engine.effortPips(for: task) == EffortPip.project(finished: finished, isActive: false, estimated: slots))
        }
    }

    @Test func theStoredHistoryFollowsEveryChange() throws {
        let (tasks, sessions) = generated(seed: 9)
        let engine = engine(tasks, sessions)
        func check(_ change: String) {
            let fresh = PlanningEngine.evaluate(tasks: engine.tasks, sessions: engine.sessions, now: engine.currentDate)
            #expect(engine.rankedPlan() == fresh, "\(change)")
        }
        check("start")
        let task = try #require(engine.addTask(title: "New", select: false))
        check("add")
        engine.setUserOverrideMinutes(for: task.id, minutes: 90)
        check("estimate")
        engine.startMenuBarTimer(for: task.id)
        engine.stopFocusSession()
        check("session")
        engine.completeTask(try #require(engine.incompleteTasks.first).id)
        check("complete")
        engine.deleteTask(try #require(engine.completedTasks.first).id)
        check("delete")
    }

    @Test func aViewThatReadsTheStoredHistorySeesTheNextSession() throws {
        let task = TaskItem(title: "Report", createdAt: now)
        let clock = ManualFocusClock(initialDate: now)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore(
            initialSnapshot: FocusStoreSnapshot(tasks: [task], sessions: [])
        ))
        _ = engine.estimate(for: task)
        engine.startMenuBarTimer(for: task.id)
        clock.advance(by: 120)
        let changed = Changed()
        withObservationTracking { _ = engine.estimate(for: task) } onChange: { changed.value = true }
        engine.stopFocusSession()
        #expect(changed.value)
        #expect(engine.estimate(for: task).actualSpentMinutes == 2)
    }

    private final class Changed: @unchecked Sendable { var value = false }

    private func engine(_ tasks: [TaskItem], _ sessions: [FocusSession]) -> PomodoroEngine {
        PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore(
            initialSnapshot: FocusStoreSnapshot(tasks: tasks, sessions: sessions)
        ))
    }

    /// Finished tasks have more than five minutes and no series, so the estimate rules do not change their samples.
    private func generated(seed: UInt64) -> (tasks: [TaskItem], sessions: [FocusSession]) {
        var random = SeededGenerator(state: seed)
        var tasks: [TaskItem] = [], sessions: [FocusSession] = []
        for index in 0..<240 {
            let isDone = index % 2 == 0
            let task = TaskItem(
                title: "Task \(index)", estimatedPomodoros: Bool.random(using: &random) ? Int.random(in: 1...8, using: &random) : nil,
                importanceScore: Double.random(in: 0...1, using: &random),
                deadline: index % 5 == 0 ? nil : now.addingTimeInterval(Double.random(in: -20...90, using: &random) * 3_600),
                userOverrideMinutes: index % 3 == 0 ? nil : Int.random(in: 30...300, using: &random),
                isCompleted: isDone, createdAt: now.addingTimeInterval(-Double(index)), completedAt: isDone ? now : nil
            )
            tasks.append(task)
            for _ in 0..<Int.random(in: isDone ? 1...6 : 0...3, using: &random) {
                let seconds = Double.random(in: 301...2_400, using: &random)
                let end = now.addingTimeInterval(-Double.random(in: 0...9e6, using: &random))
                sessions.append(FocusSession(
                    taskID: task.id, taskTitle: task.title, startedAt: end.addingTimeInterval(-seconds), endedAt: end,
                    plannedSeconds: 1_500, actualSeconds: seconds, outcome: seconds >= 1_500 ? .completed : .interrupted
                ))
            }
        }
        return (tasks, sessions.shuffled(using: &random))
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

/// The estimate and slack math as it was before the shared history. It reads all sessions again for each task.
private struct PerTaskRanking {
    struct Result {
        let estimate: Int, p50: Int, samples: Int
        let source: EstimateSource
        let spent: Double, remaining: Double
        let slack: Double?
        let status: SlackStatus
        let radarX: Double
    }

    let tasks: [TaskItem], sessions: [FocusSession]
    let now: Date

    func result(for task: TaskItem) -> Result {
        let spent = sessions.reduce(into: 0.0) { if $1.taskID == task.id { $0 += $1.actualSeconds } } / 60
        var secondsByTask: [UUID: Double] = [:]
        for session in sessions { secondsByTask[session.taskID, default: 0] += session.actualSeconds }
        let samples = tasks.filter(\.isCompleted).compactMap { secondsByTask[$0.id] }.map { $0 / 60 }.sorted()
        let estimate: Int, p50: Int, source: EstimateSource
        if let minutes = task.userOverrideMinutes {
            (estimate, p50, source) = (minutes, minutes, .userOverride)
        } else {
            p50 = max(5, Int(percentile(samples, 0.5).rounded()))
            (estimate, source) = (max(p50, Int(percentile(samples, 0.8).rounded())), .historicalBaseline)
        }
        let remaining = max(0, Double(estimate) - spent)
        let place = place(due: task.effectiveDeadline(), hours: remaining / 60, spread: spread(task.id))
        return Result(
            estimate: estimate, p50: p50, samples: samples.count, source: source, spent: spent, remaining: remaining,
            slack: place.slack, status: place.status, radarX: 1 - place.position
        )
    }

    private struct Place {
        let slack: Double?
        let status: SlackStatus
        let position: Double
    }

    private func place(due: Date?, hours: Double, spread: Double) -> Place {
        guard let due else { return Place(slack: nil, status: .noDeadline, position: 0.12 + spread * 0.12) }
        let available = PlanningEngine.availableFocusHours(hoursUntilDeadline: due.timeIntervalSince(now) / 3_600)
        let slack = available - hours, ratio = available / max(hours, 0.25)
        if due <= now { return Place(slack: slack, status: .overdue, position: 0.94 + spread * 0.02) }
        if ratio <= 2 || slack <= 2 {
            let pressure = max(min(max((2 - ratio) / 2, 0), 1), min(max((2 - slack) / 4, 0), 1))
            return Place(slack: slack, status: .guardRail, position: 0.65 + pressure * 0.26 + spread * 0.02)
        }
        let slackTightness = min(max(1 - log2(1 + max(0, slack - 2)) / log2(27), 0), 1)
        let runwayTightness = min(max(1 - log2(1 + max(0, ratio - 2)) / log2(19), 0), 1)
        let tightness = max(slackTightness, runwayTightness)
        return Place(slack: slack, status: .calm, position: 0.16 + tightness * 0.40 + spread * 0.02)
    }

    private func percentile(_ sorted: [Double], _ quantile: Double) -> Double {
        let position = quantile * Double(sorted.count - 1)
        let lower = Int(floor(position)), upper = Int(ceil(position))
        return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - Double(lower))
    }

    private func spread(_ id: UUID) -> Double {
        let hash = withUnsafeBytes(of: id.uuid) { bytes in
            bytes.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        }
        return Double(hash % 10_000) / 10_000
    }
}
