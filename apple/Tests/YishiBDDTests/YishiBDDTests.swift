import Foundation
import Testing
@testable import YishiCore
@testable import YishiUI

@MainActor
final class YishiBDDWorld {
    static let referenceDate = Date(timeIntervalSince1970: 1_765_171_200) // 2025-12-08 05:20:00 UTC

    let clock: ManualFocusClock
    let store: InMemoryFocusStore
    var engine: PomodoroEngine
    var macSidebar = MacSidebarState.full
    var macTimerPresented = false
    var macInspectorNeedsSpace = false
    var macDestination = MacSidebarDestination.planning
    var recordedRadarX: [String: Double] = [:]
    var calendarEvents: [CalendarEvent] = []
    var scheduleSelection = ScheduleDaySelection()
    var priorScheduleSelection = ScheduleDaySelection()
    var scheduleReplayOpen = false
    var scheduleHeadings: [(day: ScheduleDay, isFuture: Bool)] = []
    var aggregatedEvents: [CalendarEvent] = []
    var recordedSessions: [FocusSession] = []
    var originalReminder: TaskReminderRequest?
    var pendingTaskReminders: [TaskReminderRequest] = []
    var pendingTimerAlerts: [String: TimerAlertRequest] = [:]
    var originalRecurringTaskID: UUID?
    var laterSearch = ""
    var lastLoupeEvaluation: LoupeWindowEvaluation?
    var lastInspection: RibbonInspection?
    var returnButtonVisible = false
    var timelinePointerDrag: TimelinePointerDrag?
    var lastTimelineOffset: Double?
    var reachedTimelineDragThreshold = false
    var mindfulBreakRecorder: MindfulBreakRecorder?
    var lastDialSnap: DialSnapResult?
    var lastStepCheckAskedToComplete = false
    var quickAddDraft: QuickAddDraft?
    var taskTiming = TaskTiming()
    var openedTask: TaskItem?
    var openedQueueItem: QueueItem?
    let touchFeedback = TouchFeedback()
    var effortPopover: EffortPopover?
    var timerPageIsOpen = true
    let sync = CloudSyncBDDWorld()
    let dataSafety = DataSafetyBDDWorld()
    let completed = CompletedTaskBDDWorld()
    let replay = DayReplayBDDWorld()
    var longOverrun: LongOverrun?

    init() {
        self.clock = ManualFocusClock(initialDate: Self.referenceDate)
        self.store = InMemoryFocusStore()
        self.engine = PomodoroEngine(clock: clock, store: store)
    }

    func reloadEngineFromStore() {
        self.engine = PomodoroEngine(clock: clock, store: store)
    }

    func task(titled title: String) throws -> TaskItem {
        guard let found = engine.tasks.first(where: { $0.title == title }) else {
            throw GherkinStepError.assertionFailed("Task titled '\(title)' not found")
        }
        return found
    }

    func evaluation(titled title: String) throws -> PlannedTaskEvaluation {
        let plan = engine.rankedPlan()
        guard let found = plan.first(where: { $0.task.title == title }) else {
            throw GherkinStepError.assertionFailed("Active ranked evaluation for '\(title)' not found")
        }
        return found
    }

    func queue(named name: String) throws -> BudgetedQueue {
        guard let found = engine.queues.first(where: { $0.name == name }) else {
            throw GherkinStepError.assertionFailed("Queue named '\(name)' not found")
        }
        return found
    }

    func queueEvaluation(named name: String) throws -> BudgetedQueueEvaluation {
        let queue = try queue(named: name)
        guard let found = engine.queueEvaluations().first(where: { $0.queue.id == queue.id }) else {
            throw GherkinStepError.assertionFailed("Evaluation for queue '\(name)' not found")
        }
        return found
    }
}

@MainActor
@Suite("YishiBDD Specifications")
struct YishiBDDTests {
    private static func discoverFeatureFiles() throws -> [URL] {
        // Resolve repository root from apple/Tests/YishiBDDTests/YishiBDDTests.swift -> repo root
        let currentFile = URL(fileURLWithPath: #filePath)
        let repoRoot = currentFile
            .deletingLastPathComponent() // YishiBDDTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // apple
            .deletingLastPathComponent() // repo root
        let featuresDir = repoRoot
            .appendingPathComponent("specs", isDirectory: true)
            .appendingPathComponent("features", isDirectory: true)

        let entries = try FileManager.default.contentsOfDirectory(
            at: featuresDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        let featureFiles = entries
            .filter { $0.pathExtension.lowercased() == "feature" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        guard !featureFiles.isEmpty else {
            throw GherkinStepError.assertionFailed("No .feature files found under \(featuresDir.path)")
        }
        return featureFiles
    }

    @Test("All Gherkin specifications under specs/features/*.feature execute cleanly with zero unbound steps")
    func runAllFeatureSpecifications() throws {
        let featureURLs = try Self.discoverFeatureFiles()
        let registry = try Self.makeRegistry()

        var executedScenarios = 0
        for url in featureURLs {
            let contents = try String(contentsOf: url, encoding: .utf8)
            let feature = try GherkinParser.parse(contents: contents, filePath: url.lastPathComponent)
            try registry.execute(feature: feature) {
                YishiBDDWorld()
            }
            executedScenarios += feature.scenarios.count
        }

        #expect(featureURLs.count >= 4)
        #expect(executedScenarios >= 23)
    }

    @Test("Gherkin step runner rejects unbound steps to prevent spec-to-test drift")
    func unboundStepFailsFast() throws {
        let feature = try GherkinParser.parse(
            contents: """
            Feature: Drift detection
              Scenario: Missing binding
                Given an unbound step that has no implementation
            """,
            filePath: "drift.feature"
        )
        let registry = GherkinStepRegistry<YishiBDDWorld>()
        #expect(throws: GherkinStepError.self) {
            try registry.execute(feature: feature) { YishiBDDWorld() }
        }
    }

    private static func makeRegistry() throws -> GherkinStepRegistry<YishiBDDWorld> {
        let registry = GherkinStepRegistry<YishiBDDWorld>()

        try registerSetupSteps(on: registry)
        try registerTaskCreationSteps(on: registry)
        try registerTaskInteractionSteps(on: registry)
        try registerFocusActionSteps(on: registry)
        try registerPlanningAssertionSteps(on: registry)
        try registerCompletedTaskAssertionSteps(on: registry)
        try registerFocusAssertionSteps(on: registry)
        try CalendarTimelineBDDSteps.register(on: registry)
        try ScheduleBDDSteps.register(on: registry)
        try ScheduleLayoutBDDSteps.register(on: registry)
        try DayReplayBDDSteps.register(on: registry)
        try TimelinePointerDragBDDSteps.register(on: registry)
        try BudgetedQueueBDDSteps.register(on: registry)
        try MacSidebarBDDSteps.register(on: registry)
        try CloudSyncBDDSteps.register(on: registry)
        try DataSafetyBDDSteps.register(on: registry)
        try CompletedTaskBDDSteps.register(on: registry)
        try LocalizationBDDSteps.register(on: registry)
        try TaskFirstBDDSteps.register(on: registry)
        try TaskReminderBDDSteps.register(on: registry)
        try TimerAlertBDDSteps.register(on: registry)
        try RecurringTaskBDDSteps.register(on: registry)
        try MoveTaskBDDSteps.register(on: registry)
        try TaskStepBDDSteps.register(on: registry)
        try TaskEditorBDDSteps.register(on: registry)
        try NestedStepBDDSteps.register(on: registry)
        try MenuBarBDDSteps.register(on: registry)
        try PlanningLaterBDDSteps.register(on: registry)
        try PlanningRadarBDDSteps.register(on: registry)
        try TouchFeedbackBDDSteps.register(on: registry)
        try TaskRankingBDDSteps.register(on: registry)
        try QuickAddBDDSteps.register(on: registry)
        try TaskFormBDDSteps.register(on: registry)
        try DailyTaskOrderBDDSteps.register(on: registry)
        try ResumeFirstBDDSteps.register(on: registry)
        try FocusLiveActivityBDDSteps.register(on: registry)
        try MindfulBreakBDDSteps.register(on: registry)
        try TaskWidgetBDDSteps.register(on: registry)
        try TodayWidgetBDDSteps.register(on: registry)
        try SettingsPageBDDSteps.register(on: registry)
        try SessionTimeBDDSteps.register(on: registry)

        return registry
    }

    private static func registerSetupSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("an empty planning workspace at reference time") { world, _ in
            #expect(world.engine.tasks.isEmpty)
        }

        try registry.register(
            "(\\d+) completed historical tasks with recorded durations ([0-9, ]+ and [0-9]+|[0-9]+ and [0-9]+) minutes"
        ) { world, captures in
            let expectedCount = Int(captures[0]) ?? 0
            let cleaned = captures[1]
                .replacingOccurrences(of: " and ", with: ",")
                .split(separator: ",")
                .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            #expect(cleaned.count == expectedCount)

            let previousSettings = world.engine.settings
            world.engine.settings = FocusSettings(endBehavior: .keepCounting)
            defer { world.engine.settings = previousSettings }
            for (idx, minutes) in cleaned.enumerated() {
                guard let task = world.engine.addTask(
                    title: "Historical task \(idx + 1)",
                    importanceScore: TaskImportancePreset.important.score,
                    select: true
                ) else {
                    throw GherkinStepError.assertionFailed("Failed to create historical task")
                }
                world.engine.launchFocus(on: task.id)
                world.clock.advance(by: TimeInterval(minutes * 60))
                world.engine.tick()
                _ = world.engine.completeFocusedTask()
            }
            // Reset clock back to reference time so subsequent relative deadlines stay deterministic
            world.clock.set(YishiBDDWorld.referenceDate)
        }
    }

    private static func registerTaskCreationSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I add a task titled \"([^\"]+)\" with title only") { world, captures in
            let created = world.engine.addTask(title: captures[0])
            #expect(created != nil)
        }

        try registry.register(
            "I add an important task \"([^\"]+)\" due in (\\d+) hours with manual duration (\\d+) minutes"
        ) { world, captures in
            let hours = Double(captures[1]) ?? 0
            let minutes = Int(captures[2]) ?? 0
            let deadline = world.clock.now().addingTimeInterval(hours * 3600)
            let created = world.engine.addTask(
                title: captures[0],
                importanceScore: TaskImportancePreset.important.score,
                deadline: deadline,
                userOverrideMinutes: minutes,
                select: false
            )
            #expect(created != nil)
        }

        try registry.register("I add an important task \"([^\"]+)\" due in (\\d+) hours") { world, captures in
            let hours = Double(captures[1]) ?? 0
            let deadline = world.clock.now().addingTimeInterval(hours * 3600)
            let created = world.engine.addTask(
                title: captures[0],
                importanceScore: TaskImportancePreset.important.score,
                deadline: deadline,
                select: false
            )
            #expect(created != nil)
        }

        try registry.register("I add an important task \"([^\"]+)\" with no deadline") { world, captures in
            let created = world.engine.addTask(
                title: captures[0],
                importanceScore: TaskImportancePreset.important.score,
                deadline: nil,
                select: false
            )
            #expect(created != nil)
        }

        try registry.register("I add a normal task \"([^\"]+)\" with no deadline") { world, captures in
            let created = world.engine.addTask(
                title: captures[0],
                importanceScore: TaskImportancePreset.normal.score,
                deadline: nil,
                select: false
            )
            #expect(created != nil)
        }
    }

    private static func registerTaskInteractionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I set manual duration override of (\\d+) minutes on \"([^\"]+)\"") { world, captures in
            let minutes = Int(captures[0]) ?? 0
            let task = try world.task(titled: captures[1])
            world.engine.setUserOverrideMinutes(for: task.id, minutes: minutes)
        }

        try registry.register("I record the radar X position of \"([^\"]+)\"") { world, captures in
            let eval = try world.evaluation(titled: captures[0])
            world.recordedRadarX[captures[0]] = eval.radarX
        }

        try registry.register("I drag the importance of \"([^\"]+)\" to ([0-9.]+)") { world, captures in
            let task = try world.task(titled: captures[0])
            let score = Double(captures[1]) ?? 0.5
            world.engine.updateImportance(for: task.id, importanceScore: score)
        }

        try registry.register("I select radar dot for \"([^\"]+)\"") { world, captures in
            let task = try world.task(titled: captures[0])
            world.engine.toggleRadarTaskInspection(task.id)
        }

        try registry.register("I tap empty space on the radar") { world, _ in
            world.engine.clearPlanningInspection()
        }

        try registry.register("I restore completed task \"([^\"]+)\"") { world, captures in
            let task = try world.task(titled: captures[0])
            let restored = world.engine.restoreTask(task.id)
            #expect(restored?.id == task.id)
        }
    }

    private static func registerFocusActionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I launch focus on \"([^\"]+)\"") { world, captures in
            let task = try world.task(titled: captures[0])
            world.engine.launchFocus(on: task.id)
        }

        try registry.register("(\\d+) minutes of focus elapse") { world, captures in
            let minutes = Double(captures[0]) ?? 0
            world.clock.advance(by: minutes * 60)
            world.engine.tick()
        }

        try registry.register("I log and complete the active focus task") { world, _ in
            #expect(world.engine.completeFocusedTask() != nil)
        }

        let settingsStep = #"the focus settings are ([0-9]+) minutes of focus and ([0-9]+) minutes of break"#
        try registry.register(settingsStep) { world, values in
            world.engine.settings = FocusSettings(
                focusMinutes: try #require(Int(values[0])),
                breakMinutes: try #require(Int(values[1]))
            )
        }
        try registry.register("focus is set to keep counting") { world, _ in
            world.engine.settings = FocusSettings(endBehavior: .keepCounting)
        }
        try registry.register("I start the next focus block") { world, _ in world.engine.startFocus() }
        try registry.register("I log and start a break") { world, _ in
            let session = world.engine.logAndStartBreak()
            #expect(session != nil)
        }

        try registry.register("I stop the active focus session") { world, _ in
            let session = world.engine.stopFocusSession()
            #expect(session != nil)
        }

        try registry.register("I complete the focused task directly from Focus") { world, _ in
            let completed = world.engine.completeFocusedTask()
            #expect(completed != nil)
        }
    }

    private static func registerPlanningAssertionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("task \"([^\"]+)\" should be in quadrant (Q[1-4])") { world, captures in
            let eval = try world.evaluation(titled: captures[0])
            #expect(eval.quadrant.rawValue == captures[1])
        }

        try registry.register("task \"([^\"]+)\" should have slack status (\\w+)") { world, captures in
            let eval = try world.evaluation(titled: captures[0])
            #expect(eval.slackStatus.rawValue == captures[1])
        }

        try registry.register(
            "task \"([^\"]+)\" should have estimate source (\\w+) of (\\d+) minutes"
        ) { world, captures in
            let eval = try world.evaluation(titled: captures[0])
            let expectedMinutes = Int(captures[2]) ?? -1
            #expect(eval.estimate.source.rawValue == captures[1])
            #expect(eval.estimate.activeEstimateMinutes == expectedMinutes)
        }

        try registry.register("task \"([^\"]+)\" should have estimate source (\\w+)") { world, captures in
            let eval = try world.evaluation(titled: captures[0])
            #expect(eval.estimate.source.rawValue == captures[1])
        }

        try registry.register("task \"([^\"]+)\" should have baseline sample count (\\d+)") { world, captures in
            let eval = try world.evaluation(titled: captures[0])
            let expectedSamples = Int(captures[1]) ?? -1
            #expect(eval.estimate.sampleCount == expectedSamples)
        }

        try registry.register("task \"([^\"]+)\" should be on the calm side of the guard line") { world, captures in
            let eval = try world.evaluation(titled: captures[0])
            #expect(eval.radarX > PlanningEngine.guardLineX)
        }

        try registry.register("task \"([^\"]+)\" should be on the urgent side of the guard line") { world, captures in
            let eval = try world.evaluation(titled: captures[0])
            #expect(eval.radarX < PlanningEngine.guardLineX)
        }

        try registry.register("task \"([^\"]+)\" should be ranked Next #1") { world, captures in
            let next = world.engine.rankedPlan().first
            #expect(next?.task.title == captures[0])
            #expect(next?.rank == 1)
        }

        try registry.register("the radar X position of \"([^\"]+)\" should remain unchanged") { world, captures in
            let eval = try world.evaluation(titled: captures[0])
            guard let previousX = world.recordedRadarX[captures[0]] else {
                throw GherkinStepError.assertionFailed("No recorded radar X for '\(captures[0])'")
            }
            #expect(abs(eval.radarX - previousX) < 0.000_001)
        }

        try registry.register("no planning task should be inspected") { world, _ in
            #expect(world.engine.inspectedTaskID == nil)
        }

        try registry.register("the inspected planning task should be \"([^\"]+)\"") { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.inspectedTaskID == task.id)
        }

        try registry.register("task \"([^\"]+)\" should not appear in the active ranked plan") { world, captures in
            let plan = world.engine.rankedPlan()
            #expect(!plan.contains(where: { $0.task.title == captures[0] }))
        }

        try registry.register("task \"([^\"]+)\" should remain in the active ranked plan") { world, captures in
            let plan = world.engine.rankedPlan()
            #expect(plan.contains(where: { $0.task.title == captures[0] }))
        }
    }

    private static func registerCompletedTaskAssertionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(
            "completed tasks sorted by recency should be \"([^\"]+)\" then \"([^\"]+)\""
        ) { world, captures in
            let titles = world.engine.completedTasksSortedByRecency.map(\.title)
            #expect(titles == [captures[0], captures[1]])
        }

        try registry.register("completed tasks sorted by recency should be \"([^\"]+)\" only") { world, captures in
            let titles = world.engine.completedTasksSortedByRecency.map(\.title)
            #expect(titles == [captures[0]])
        }

        try registry.register("the pending undo completion task should be \"([^\"]+)\"") { world, captures in
            #expect(world.engine.pendingUndoCompletion?.taskTitle == captures[0])
        }

        try registry.register("the pending undo completion should be empty") { world, _ in
            #expect(world.engine.pendingUndoCompletion == nil)
        }
    }

    private static func registerFocusAssertionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the timer accent should be (terracotta|slate)") { world, captures in
            let expected: FocusTimerAccent = captures[0] == "terracotta" ? .terracotta : .slate
            #expect(world.engine.timerAccent(at: world.clock.now()) == expected)
        }

        try registry.register("the active focus task should be \"([^\"]+)\"") { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.selectedTaskID == task.id)
        }

        try registry.register("the Pomodoro phase should be (\\w+)") { world, captures in
            let expected: PomodoroPhase
            switch captures[0] {
            case "ready": expected = .ready
            case "focusing": expected = .focusing
            case "paused": expected = .paused
            case "overrun": expected = .overrun
            case "breakTime": expected = .breakTime
            case "breakOver": expected = .breakOver
            default:
                throw GherkinStepError.assertionFailed("Unknown phase '\(captures[0])'")
            }
            #expect(world.engine.phase == expected)
        }

        try registry.register("the active focus session should be bound to \"([^\"]+)\"") { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.activeSession?.taskID == task.id)
            #expect(world.engine.selectedTaskID == task.id)
        }

        try registry.register("the displayed timer text should be \"([^\"]+)\"") { world, captures in
            #expect(world.engine.displayTimeText() == captures[0])
        }

        try registry.register("the displayed timer text should not contain \"([^\"]+)\"") { world, captures in
            #expect(!world.engine.displayTimeText().contains(captures[0]))
        }

        try registry.register("task \"([^\"]+)\" should have (\\d+) recorded actual minutes") { world, captures in
            let task = try world.task(titled: captures[0])
            let expectedMinutes = Double(captures[1]) ?? -1
            let actual = world.engine.actualMinutes(for: task.id)
            #expect(abs(actual - expectedMinutes) < 0.01)
        }
    }
}
