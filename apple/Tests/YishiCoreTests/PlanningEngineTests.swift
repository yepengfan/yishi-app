import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("PlanningEngine & DurationEstimator")
struct PlanningEngineTests {
    private let referenceDate = Date(timeIntervalSince1970: 1_765_171_200) // 2025-12-08 05:20:00 UTC

    @Test("Legacy v0 TaskItem JSON decodes cleanly with default planning attributes")
    func legacyTaskItemDecoding() throws {
        let json = """
        {
          "createdAt": "2025-12-08T05:20:00Z",
          "estimatedPomodoros": 3,
          "id": "11111111-1111-1111-1111-111111111111",
          "isCompleted": false,
          "title": "Legacy task"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(TaskItem.self, from: Data(json.utf8))

        #expect(decoded.title == "Legacy task")
        #expect(decoded.estimatedPomodoros == 3)
        #expect(decoded.importanceScore == TaskImportancePreset.important.score)
        #expect(decoded.isImportant)
        #expect(decoded.deadline == nil)
        #expect(decoded.userOverrideMinutes == nil)
        #expect(decoded.completedAt == nil)
    }

    @Test("DurationEstimator follows precedence: userOverride > historicalBaseline (>=3) > defaultPrior")
    func durationEstimatorPrecedence() {
        let activeTask = TaskItem(
            id: UUID(uuidString: "aaaaaaaa-0000-0000-0000-000000000001") ?? UUID(),
            title: "Target task",
            estimatedPomodoros: 3,
            createdAt: referenceDate
        )

        // With 0 historical tasks -> falls back to defaultPrior using task's estimatedPomodoros (75m)
        let priorFromPomodoros = DurationEstimator.estimate(
            for: activeTask,
            allTasks: [activeTask],
            sessions: []
        )
        #expect(priorFromPomodoros.source == .defaultPrior)
        #expect(priorFromPomodoros.activeEstimateMinutes == 75)
        #expect(priorFromPomodoros.sampleCount == 0)

        // Task without estimatedPomodoros -> falls back to 50m default prior
        let plainTask = TaskItem(title: "Plain task", createdAt: referenceDate)
        let plainPrior = DurationEstimator.estimate(
            for: plainTask,
            allTasks: [plainTask],
            sessions: []
        )
        #expect(plainPrior.source == .defaultPrior)
        #expect(plainPrior.activeEstimateMinutes == DurationEstimator.defaultPriorMinutes)

        // With 3 completed historical tasks (30m, 60m, 90m) -> historicalBaseline P50=60, P80=78
        var allTasks: [TaskItem] = [activeTask]
        var sessions: [FocusSession] = []
        for (idx, minutes) in [30, 60, 90].enumerated() {
            let taskID = UUID()
            allTasks.append(
                TaskItem(
                    id: taskID,
                    title: "Done \(idx)",
                    isCompleted: true,
                    createdAt: referenceDate.addingTimeInterval(-3600),
                    completedAt: referenceDate
                )
            )
            sessions.append(
                FocusSession(
                    taskID: taskID,
                    taskTitle: "Done \(idx)",
                    startedAt: referenceDate.addingTimeInterval(TimeInterval(-minutes * 60)),
                    endedAt: referenceDate,
                    plannedSeconds: 1500,
                    actualSeconds: TimeInterval(minutes * 60),
                    outcome: .completed
                )
            )
        }

        let baseline = DurationEstimator.estimate(
            for: activeTask,
            allTasks: allTasks,
            sessions: sessions
        )
        #expect(baseline.source == .historicalBaseline)
        #expect(baseline.sampleCount == 3)
        #expect(baseline.p50Minutes == 60)
        #expect(baseline.p80Minutes == 78)
        #expect(baseline.activeEstimateMinutes == 78)

        // Manual override wins over historicalBaseline
        var overriddenTask = activeTask
        overriddenTask.userOverrideMinutes = 120
        let overridden = DurationEstimator.estimate(
            for: overriddenTask,
            allTasks: allTasks,
            sessions: sessions
        )
        #expect(overridden.source == .userOverride)
        #expect(overridden.activeEstimateMinutes == 120)
        #expect(overridden.p50Minutes == 120)
        #expect(overridden.p80Minutes == 120)
        #expect(overridden.sampleCount == 3)
    }

    @Test("Slack urgency engine handles no deadline, calm, guardRail, and overdue deterministically")
    func slackUrgencyClassificationAndCoordinates() {
        let noDeadline = TaskItem(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000001") ?? UUID(),
            title: "No DDL",
            importanceScore: 0.72,
            createdAt: referenceDate
        )
        let calmTask = TaskItem(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000002") ?? UUID(),
            title: "Calm 4 days",
            importanceScore: 0.72,
            deadline: referenceDate.addingTimeInterval(96 * 3600),
            userOverrideMinutes: 50,
            createdAt: referenceDate
        )
        let guardRailTask = TaskItem(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000003") ?? UUID(),
            title: "Tight 18 hours",
            importanceScore: 0.72,
            deadline: referenceDate.addingTimeInterval(18 * 3600),
            userOverrideMinutes: 120,
            createdAt: referenceDate
        )
        let overdueTask = TaskItem(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000004") ?? UUID(),
            title: "Overdue",
            importanceScore: 0.72,
            deadline: referenceDate.addingTimeInterval(-3600),
            userOverrideMinutes: 30,
            createdAt: referenceDate
        )

        let plan = PlanningEngine.evaluate(
            tasks: [noDeadline, calmTask, guardRailTask, overdueTask],
            sessions: [],
            now: referenceDate
        )

        #expect(PlanningEngine.defaultXAxisDirection == .slackRightward)
        #expect(abs(PlanningEngine.guardLineX() - 0.37) < 0.000_001)
        #expect(plan.map(\.task.title) == ["Overdue", "Tight 18 hours", "Calm 4 days", "No DDL"])
        #expect(plan[0].slackStatus == .overdue)
        #expect(plan[0].quadrant == .q1)
        #expect(plan[0].radarX >= 0.04 && plan[0].radarX <= 0.06)

        #expect(plan[1].slackStatus == .guardRail)
        #expect(plan[1].quadrant == .q1)
        #expect(plan[1].radarX >= 0.07 && plan[1].radarX <= 0.35)

        #expect(plan[2].slackStatus == .calm)
        #expect(plan[2].quadrant == .q2)
        #expect(plan[2].radarX >= 0.42 && plan[2].radarX <= 0.84)

        #expect(plan[3].slackStatus == .noDeadline)
        #expect(plan[3].quadrant == .q2)
        #expect(plan[3].radarX >= 0.76 && plan[3].radarX <= 0.88)
    }

    @Test("RadarXAxisDirection cleanly mirrors X coordinates and guard line between urgencyRightward and slackRightward")
    func radarXAxisDirectionMirroring() {
        let task = TaskItem(
            id: UUID(uuidString: "20000000-0000-0000-0000-000000000001") ?? UUID(),
            title: "Tight Q1",
            importanceScore: 0.80,
            deadline: referenceDate.addingTimeInterval(12 * 3600),
            userOverrideMinutes: 240,
            createdAt: referenceDate
        )

        let rightward = PlanningEngine.evaluate(
            tasks: [task],
            sessions: [],
            now: referenceDate,
            axisDirection: .urgencyRightward
        )[0]
        let slackRightward = PlanningEngine.evaluate(
            tasks: [task],
            sessions: [],
            now: referenceDate,
            axisDirection: .slackRightward
        )[0]

        #expect(abs((rightward.radarX + slackRightward.radarX) - 1.0) < 0.000_001)
        #expect(rightward.radarX > PlanningEngine.guardLineX(for: .urgencyRightward))
        #expect(slackRightward.radarX < PlanningEngine.guardLineX(for: .slackRightward))
        #expect(rightward.quadrant == .q1)
        #expect(slackRightward.quadrant == .q1)
    }

    @Test("Anti-slip ranking orders Q1 > Q2 > Q3 > Q4 and ignores completed tasks")
    func antiSlipQuadrantRankingOrder() {
        let q4 = TaskItem(
            title: "Q4 Normal Calm",
            importanceScore: 0.20,
            deadline: nil,
            createdAt: referenceDate
        )
        let q3 = TaskItem(
            title: "Q3 Normal Urgent",
            importanceScore: 0.25,
            deadline: referenceDate.addingTimeInterval(2 * 3600),
            userOverrideMinutes: 30,
            createdAt: referenceDate
        )
        let q2 = TaskItem(
            title: "Q2 Important Calm",
            importanceScore: 0.75,
            deadline: referenceDate.addingTimeInterval(72 * 3600),
            userOverrideMinutes: 50,
            createdAt: referenceDate
        )
        let q1 = TaskItem(
            title: "Q1 Important Urgent",
            importanceScore: 0.80,
            deadline: referenceDate.addingTimeInterval(6 * 3600),
            userOverrideMinutes: 150,
            createdAt: referenceDate
        )
        let completed = TaskItem(
            title: "Completed Done",
            importanceScore: 0.95,
            deadline: referenceDate.addingTimeInterval(-3600),
            isCompleted: true,
            createdAt: referenceDate,
            completedAt: referenceDate
        )

        let ranked = PlanningEngine.evaluate(
            tasks: [q4, completed, q3, q2, q1],
            sessions: [],
            now: referenceDate
        )

        #expect(ranked.map(\.quadrant) == [.q1, .q2, .q3, .q4])
        #expect(ranked.map(\.rank) == [1, 2, 3, 4])
        #expect(ranked.first?.task.title == "Q1 Important Urgent")
    }

    @Test("Updating importance score clamps to 0...1 and keeps App-computed radarX immutable")
    func importanceUpdateLocksRadarX() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore(), seedIfEmpty: false)
        guard let task = engine.addTask(
            title: "Draggable task",
            importanceScore: 0.20,
            deadline: referenceDate.addingTimeInterval(48 * 3600),
            userOverrideMinutes: 50
        ) else {
            Issue.record("Expected task creation")
            return
        }

        let before = engine.rankedPlan().first
        #expect(before?.quadrant == .q4)
        let originalX = before?.radarX ?? -1

        engine.updateImportance(for: task.id, importanceScore: 1.5)
        let after = engine.rankedPlan().first
        #expect(after?.task.importanceScore == 1.0)
        #expect(after?.quadrant == .q2)
        #expect(abs((after?.radarX ?? -2) - originalX) < 0.000_001)
        #expect(after?.radarY == 0.0)
    }

    @Test("Seed data spans all four quadrants (Q1-Q4) with Q1 ranked Next #1")
    func seedDataSpansAllQuadrants() {
        let snapshot = FocusSeedData.makeInitialSnapshot(now: referenceDate)
        let ranked = PlanningEngine.evaluate(
            tasks: snapshot.tasks,
            sessions: snapshot.sessions,
            now: referenceDate
        )
        let quadrants = Set(ranked.map(\.quadrant))
        #expect(quadrants == Set(EisenhowerQuadrant.allCases))
        #expect(ranked.first?.quadrant == .q1)
    }

    @Test("Available focus hours and urgency are continuous and monotonic as now approaches deadline")
    func availableFocusHoursAndUrgencyMonotonicity() {
        let deadline = referenceDate.addingTimeInterval(36 * 3600)
        let task = TaskItem(
            id: UUID(uuidString: "30000000-0000-0000-0000-000000000001") ?? UUID(),
            title: "Monotonicity check",
            importanceScore: 0.80,
            deadline: deadline,
            userOverrideMinutes: 120,
            createdAt: referenceDate
        )

        var previousAvailable: Double = .infinity
        var previousUrgency: Double = -.infinity

        // Step hour-by-hour across 36h -> 1h (including 24h, 13h, 12h, 11h, and 4h boundaries)
        for hoursRemaining in stride(from: 36.0, through: 1.0, by: -1.0) {
            let now = deadline.addingTimeInterval(-hoursRemaining * 3600)
            let eval = PlanningEngine.evaluateSingle(
                task: task,
                allTasks: [task],
                sessions: [],
                now: now
            )
            let available = eval.availableFocusHours ?? -1
            #expect(available <= previousAvailable + 0.000_001)
            #expect(eval.urgencyScore >= previousUrgency - 0.000_001)
            previousAvailable = available
            previousUrgency = eval.urgencyScore
        }
    }

    @Test("Projected guard line always separates guard-rail dots from calm dots in plot coordinates")
    func projectedGuardLineSeparatesGuardRailAndCalmDots() {
        let width = 320.0
        let height = 172.0
        let padX = width * PlanningEngine.radarHorizontalPaddingRatio
        let padY = height * PlanningEngine.radarVerticalPaddingRatio

        let lowestPressureGuardUrgency = 0.65
        let tightestCalmUrgency = 0.58

        for direction in [RadarXAxisDirection.slackRightward, .urgencyRightward] {
            let guardNormalized = PlanningEngine.guardLineX(for: direction)
            let guardRailNormalized = PlanningEngine.mapUrgencyToRadarX(
                lowestPressureGuardUrgency,
                direction: direction
            )
            let calmNormalized = PlanningEngine.mapUrgencyToRadarX(
                tightestCalmUrgency,
                direction: direction
            )

            let guardX = PlanningEngine.projectedX(for: guardNormalized, width: width, paddingX: padX)
            let guardRailX = PlanningEngine.projectedX(for: guardRailNormalized, width: width, paddingX: padX)
            let calmX = PlanningEngine.projectedX(for: calmNormalized, width: width, paddingX: padX)
            let midY = PlanningEngine.projectedY(
                for: PlanningEngine.importanceAxisY,
                height: height,
                paddingY: padY
            )

            #expect(abs(midY - height * 0.5) < 0.000_001)
            if direction == .slackRightward {
                #expect(guardRailX < guardX)
                #expect(calmX > guardX)
            } else {
                #expect(guardRailX > guardX)
                #expect(calmX < guardX)
            }
        }
    }
}

@MainActor
@Suite("FocusCompletionFlow")
struct FocusCompletionFlowTests {
    private let referenceDate = Date(timeIntervalSince1970: 1_765_171_200)

    @Test("stopFocusSession records actual time, keeps task open, and inspects it for Planning return")
    func stopFocusSessionKeepsTaskOpenAndInspectsIt() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore(), seedIfEmpty: false)
        guard let task = engine.addTask(
            title: "Active work",
            importanceScore: 0.80,
            deadline: referenceDate.addingTimeInterval(16 * 3600),
            userOverrideMinutes: 100
        ) else {
            Issue.record("Expected task creation")
            return
        }

        engine.launchFocus(on: task.id)
        clock.advance(by: 12 * 60)
        let recorded = engine.stopFocusSession()

        #expect(recorded != nil)
        #expect(recorded?.outcome == .interrupted)
        #expect(recorded?.actualSeconds == TimeInterval(12 * 60))
        #expect(engine.phase == .ready)
        #expect(engine.tasks.first(where: { $0.id == task.id })?.isCompleted == false)
        #expect(engine.inspectedTaskID == task.id)
    }

    @Test("completeFocusedTask finishes active or ready task, advances Next #1, and clears inspection")
    func completeFocusedTaskFinishesSessionAndAdvancesNext() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore(), seedIfEmpty: false)
        guard let q1 = engine.addTask(
            title: "Urgent Q1",
            importanceScore: 0.85,
            deadline: referenceDate.addingTimeInterval(10 * 3600),
            userOverrideMinutes: 120
        ),
        let q2 = engine.addTask(
            title: "Next Q2",
            importanceScore: 0.72,
            deadline: referenceDate.addingTimeInterval(72 * 3600),
            userOverrideMinutes: 50,
            select: false
        ) else {
            Issue.record("Expected tasks to be created")
            return
        }

        engine.launchFocus(on: q1.id)
        clock.advance(by: 18 * 60)
        let completed = engine.completeFocusedTask()

        #expect(completed?.id == q1.id)
        #expect(engine.phase == .ready)
        #expect(engine.tasks.first(where: { $0.id == q1.id })?.isCompleted == true)
        #expect(abs(engine.actualMinutes(for: q1.id) - 18.0) < 0.01)
        #expect(engine.selectedTaskID == q2.id)
        #expect(engine.inspectedTaskID == nil)

        // Completing while in .ready (no active session) also marks current task done cleanly
        let completedSecond = engine.completeFocusedTask()
        #expect(completedSecond?.id == q2.id)
        #expect(engine.tasks.first(where: { $0.id == q2.id })?.isCompleted == true)
        #expect(engine.rankedPlan().isEmpty)
        #expect(engine.selectedTaskID == nil)
        #expect(engine.selectedTask == nil)
    }

    @Test("Completing the last open task while actively focusing clears selectedTask and startFocus never reuses it")
    func completingLastOpenTaskClearsSelection() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore(), seedIfEmpty: false)
        guard let onlyTask = engine.addTask(title: "Only open task") else {
            Issue.record("Expected task creation")
            return
        }

        engine.launchFocus(on: onlyTask.id)
        clock.advance(by: 10 * 60)
        _ = engine.completeFocusedTask()

        #expect(engine.selectedTaskID == nil)
        #expect(engine.selectedTask == nil)

        engine.startFocus()
        #expect(engine.activeSession?.taskID != onlyTask.id)
    }

    @Test("Completing active task from Planning during a session then stopping re-picks next open task or nil")
    func completingDuringSessionThenStoppingRepicksSelection() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore(), seedIfEmpty: false)
        guard let taskA = engine.addTask(title: "Task A"),
              let taskB = engine.addTask(title: "Task B", select: false) else {
            Issue.record("Expected tasks to be created")
            return
        }

        engine.launchFocus(on: taskA.id)
        clock.advance(by: 5 * 60)
        // Complete taskA from Planning while its focus session is still running
        engine.completeTask(taskA.id)
        _ = engine.stopFocusSession()

        #expect(engine.selectedTaskID == taskB.id)
        #expect(engine.selectedTask?.isCompleted == false)
        #expect(engine.inspectedTaskID == nil)

        // Same case when taskB is the last open task
        engine.launchFocus(on: taskB.id)
        clock.advance(by: 5 * 60)
        engine.completeTask(taskB.id)
        _ = engine.stopFocusSession()

        #expect(engine.selectedTaskID == nil)
        #expect(engine.selectedTask == nil)
        #expect(engine.inspectedTaskID == nil)
    }
}
