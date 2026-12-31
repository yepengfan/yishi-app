import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("PomodoroEngine")
struct PomodoroEngineTests {
    private let baseDate = Date(timeIntervalSince1970: 1_765_171_200) // 2025-12-08 05:20:00 UTC

    private func makeEngine(
        store: InMemoryFocusStore? = nil
    ) -> (engine: PomodoroEngine, clock: ManualFocusClock) {
        let clock = ManualFocusClock(initialDate: baseDate)
        let backingStore = store ?? InMemoryFocusStore()
        let engine = PomodoroEngine(
            clock: clock,
            store: backingStore,
            settings: FocusSettings(endBehavior: .keepCounting)
        )
        return (engine, clock)
    }

    @Test("Start, pause, and resume exclude paused wall-clock time from elapsed and recorded duration")
    func startPauseResumeAccuracy() {
        let (engine, clock) = makeEngine()
        let task = engine.addTask(title: "Write engine tests", estimatedPomodoros: 2)
        #expect(task != nil)
        #expect(engine.phase == .ready)
        #expect(engine.displayTimeText() == "25:00")
        #expect(engine.ringProgress() == 1.0)
        #expect(engine.menuBarCompactTimeText() == nil)

        engine.startFocus()
        #expect(engine.phase == .focusing)
        #expect(engine.displayTimeText() == "25:00")

        clock.advance(by: 10 * 60) // 10m active
        #expect(engine.elapsedFocusSeconds() == 600)
        #expect(engine.remainingFocusSeconds() == 900)
        #expect(engine.displayTimeText() == "15:00")
        #expect(engine.menuBarCompactTimeText() == "15:00")
        #expect(abs(engine.ringProgress() - 0.6) < 0.0001)

        engine.pauseFocus()
        #expect(engine.phase == .paused)

        clock.advance(by: 7 * 60) // 7m paused must NOT count
        #expect(engine.elapsedFocusSeconds() == 600)
        #expect(engine.displayTimeText() == "15:00")

        engine.resumeFocus()
        #expect(engine.phase == .focusing)

        clock.advance(by: 5 * 60) // +5m active = 15m total active
        #expect(engine.elapsedFocusSeconds() == 900)
        #expect(engine.displayTimeText() == "10:00")

        let recorded = engine.finishSession(outcome: .interrupted)
        #expect(recorded != nil)
        #expect(recorded?.outcome == .interrupted)
        #expect(recorded?.actualSeconds == 900)
        #expect(engine.phase == .ready)
        #expect(engine.sessions.count == 1)
    }

    @Test("Flow overrun transitions cleanly, formats without + prefix, and computes two-lap blue progress")
    func flowOverrunProgressAndFormatting() {
        let (engine, clock) = makeEngine()
        _ = engine.addTask(title: "Deep work block", estimatedPomodoros: 2)

        engine.startFocus()
        #expect(engine.overrunProgress() == 0.0)

        // Exactly at 25:00 (0m overrun)
        clock.advance(by: 25 * 60)
        engine.tick()
        #expect(engine.phase == .overrun)
        #expect(engine.overrunSeconds() == 0)
        #expect(engine.overrunProgress() == 0.0)
        #expect(engine.displayTimeText() == "00:00")
        #expect(!engine.displayTimeText().contains("+"))
        #expect(engine.menuBarCompactTimeText() == "00:00")
        #expect(engine.ringProgress() == 1.0)

        // 56 seconds of overrun
        clock.advance(by: 56)
        #expect(engine.displayTimeText() == "00:56")
        #expect(!engine.displayTimeText().contains("+"))

        // 5 minutes of overrun out of 25m planned -> 0.20
        clock.advance(by: 5 * 60 - 56)
        #expect(engine.overrunSeconds() == 300)
        #expect(abs(engine.overrunProgress() - 0.2) < 0.0001)
        #expect(engine.displayTimeText() == "05:00")
        #expect(!engine.displayTimeText().contains("+"))

        // 25 minutes of overrun out of 25m planned -> 1.0
        clock.advance(by: 20 * 60)
        #expect(engine.overrunSeconds() == 1500)
        #expect(abs(engine.overrunProgress() - 1.0) < 0.0001)
        #expect(engine.displayTimeText() == "25:00")
        #expect(!engine.displayTimeText().contains("+"))

        // 40 minutes of overrun out of 25m planned -> clamped to 1.0
        clock.advance(by: 15 * 60)
        #expect(engine.overrunSeconds() == 2400)
        #expect(engine.overrunProgress() == 1.0)
        #expect(engine.displayTimeText() == "40:00")
        #expect(!engine.displayTimeText().contains("+"))

        // 1 hour 2 minutes 10 seconds of overrun -> H:MM:SS with no + prefix
        clock.advance(by: 22 * 60 + 10)
        #expect(engine.displayTimeText() == "1:02:10")
        #expect(!engine.displayTimeText().contains("+"))
        #expect(engine.overrunProgress() == 1.0)
    }

    @Test("Overrun logAndStartBreak logs total actual duration and runs 5-minute break")
    func overrunLogAndStartBreak() {
        let (engine, clock) = makeEngine()
        _ = engine.addTask(title: "Architecture review", estimatedPomodoros: 1)

        engine.startFocus()
        clock.advance(by: 30 * 60) // 25m planned + 5m overrun
        engine.tick()
        #expect(engine.phase == .overrun)

        let session = engine.logAndStartBreak()
        #expect(session?.outcome == .completed)
        #expect(session?.actualSeconds == TimeInterval(30 * 60))
        #expect(engine.phase == .breakTime)
        #expect(engine.displayTimeText() == "05:00")
        #expect(engine.ringProgress() == 1.0)

        clock.advance(by: 2 * 60)
        #expect(engine.displayTimeText() == "03:00")
        #expect(abs(engine.ringProgress() - 0.6) < 0.0001)

        clock.advance(by: 3 * 60)
        engine.tick()
        #expect(engine.phase == .breakOver)
        #expect(engine.breakContext != nil)
    }

    @Test("Completing the task in overrun marks task done and advances selection")
    func completeTaskInOverrun() {
        let (engine, clock) = makeEngine()
        let secondTask = engine.addTask(title: "Second task", estimatedPomodoros: 2, select: false)
        let firstTask = engine.addTask(title: "First task", estimatedPomodoros: 1, select: true)
        #expect(firstTask != nil && secondTask != nil)

        engine.startFocus()
        clock.advance(by: 27 * 60)
        engine.tick()

        engine.completeFocusedTask()
        let session = engine.sessions.last
        #expect(session?.outcome == .completed)
        #expect(session?.actualSeconds == TimeInterval(27 * 60))
        #expect(engine.phase == .ready)
        #expect(engine.tasks.first(where: { $0.id == firstTask?.id })?.isCompleted == true)
        #expect(engine.selectedTaskID == secondTask?.id)
    }

    @Test("Overrun logAndContinueFocus logs completed session and starts fresh focus block")
    func overrunLogAndContinueFocus() {
        let (engine, clock) = makeEngine()
        let task = engine.addTask(title: "Keep flowing", estimatedPomodoros: 3)
        #expect(task != nil)

        engine.startFocus()
        clock.advance(by: 28 * 60)
        engine.tick()

        let session = engine.logAndContinueFocus()
        #expect(session?.outcome == .completed)
        #expect(session?.actualSeconds == TimeInterval(28 * 60))
        #expect(engine.sessions.count == 1)
        #expect(engine.phase == .focusing)
        #expect(engine.activeSession?.taskID == task?.id)
        #expect(engine.displayTimeText() == "25:00")
        #expect(engine.overrunProgress() == 0.0)
    }

    @Test("Preset choice persists across engine reload and is locked while focusing")
    func presetPersistence() {
        let store = InMemoryFocusStore()
        let clock = ManualFocusClock(initialDate: baseDate)

        let engine1 = PomodoroEngine(clock: clock, store: store)
        _ = engine1.addTask(title: "Preset test")
        engine1.selectPreset(.deep)
        #expect(engine1.selectedPreset == .deep)
        #expect(engine1.displayTimeText() == "45:00")

        engine1.startFocus()
        #expect(engine1.phase == .focusing)
        engine1.selectPreset(.short) // Ignored while focusing
        #expect(engine1.selectedPreset == .deep)

        let engine2 = PomodoroEngine(clock: clock, store: store)
        #expect(engine2.selectedPreset == .deep)
        #expect(engine2.displayTimeText() == "45:00")
    }

    @Test("Custom dial focus duration clamps to 1...60m, persists, starts accurately, and locks while focusing")
    func customDialDurationPersistsAndLocksDuringFocus() {
        let store = InMemoryFocusStore()
        let (engine, _) = makeEngine(store: store)
        _ = engine.addTask(title: "Dial-tuned focus block")

        engine.selectDuration(minutes: 35)
        #expect(engine.selectedDurationMinutes == 35)
        #expect(engine.displayTimeText() == "35:00")

        engine.selectDuration(minutes: 0)
        #expect(engine.selectedDurationMinutes == 1)
        engine.selectDuration(minutes: 90)
        #expect(engine.selectedDurationMinutes == 60)

        engine.selectDuration(minutes: 35)
        let (reloaded, _) = makeEngine(store: store)
        #expect(reloaded.selectedDurationMinutes == 35)
        #expect(reloaded.displayTimeText() == "35:00")

        reloaded.startFocus()
        #expect(reloaded.activeSession?.plannedSeconds == TimeInterval(35 * 60))
        reloaded.selectDuration(minutes: 15)
        #expect(reloaded.selectedDurationMinutes == 35)
        reloaded.pauseFocus()
        reloaded.selectDuration(minutes: 1)
        #expect(reloaded.selectedDurationMinutes == 35)
    }

    @Test("Effort pips reflect completed, active, and remaining estimated Pomodoros")
    func effortPipsCalculation() {
        let (engine, clock) = makeEngine()
        guard let task = engine.addTask(title: "Pip test", estimatedPomodoros: 3) else {
            Issue.record("Expected task to be created")
            return
        }

        // Ready with 0 completed, 3 estimated -> 3 remaining
        #expect(engine.effortPips(for: task).map(\.kind) == [.remaining, .remaining, .remaining])

        // Start 1st Pomodoro -> 1 active, 2 remaining
        engine.startFocus()
        #expect(engine.effortPips(for: task).map(\.kind) == [.active, .remaining, .remaining])

        // Complete 1st Pomodoro -> 1 completed, 2 remaining
        clock.advance(by: 25 * 60)
        _ = engine.finishSession(outcome: .completed)
        #expect(engine.effortPips(for: task).map(\.kind) == [.completed, .remaining, .remaining])

        // Start 2nd Pomodoro -> 1 completed, 1 active, 1 remaining
        engine.startFocus()
        #expect(engine.effortPips(for: task).map(\.kind) == [.completed, .active, .remaining])
    }

    @Test func activeEffortFillsAgainstPlannedDurationAndFreezesOnPause() throws {
        let (engine, clock) = makeEngine()
        engine.settings = FocusSettings(endBehavior: .keepCounting)
        let task = try #require(engine.addTask(title: "Practice", userOverrideMinutes: 75))
        #expect(engine.openTimer(for: .task(task.id)) == .opened)
        engine.selectDuration(minutes: 20)
        engine.startFocus()
        #expect(engine.effortPips(for: task).first?.partialFillFraction == 0)

        clock.advance(by: 300)
        #expect(engine.effortPips(for: task).first?.partialFillFraction == 0.25)

        engine.pauseFocus()
        clock.advance(by: 300)
        #expect(engine.effortPips(for: task).first?.partialFillFraction == 0.25)

        engine.resumeFocus()
        clock.advance(by: 1_000)
        let pip = try #require(engine.effortPips(for: task).first)
        #expect(pip.kind == .active)
        #expect(pip.partialFillFraction == 1)
    }

    @Test func breakKeepsTheTaskAtItsStartingListPosition() throws {
        let (engine, clock) = makeEngine()
        engine.settings = FocusSettings(endBehavior: .automaticBreak)
        let deadline = baseDate.addingTimeInterval(7_200)
        let report = try #require(engine.addTask(title: "Report", deadline: deadline, userOverrideMinutes: 60))
        let inbox = try #require(engine.addTask(title: "Inbox", deadline: deadline, userOverrideMinutes: 45))
        #expect(engine.planningListOrder(for: engine.rankedPlan()).map(\.id) == [report.id, inbox.id])
        engine.openTimer(for: .task(report.id))
        engine.startFocus()

        clock.advance(by: 1_500)
        engine.tick()
        #expect(engine.phase == .breakTime)
        #expect(engine.rankedPlan().map(\.id) == [inbox.id, report.id])
        #expect(engine.planningListOrder(for: engine.rankedPlan()).map(\.id) == [report.id, inbox.id])

        engine.completeTask(report.id)
        #expect(engine.planningListOrder(for: engine.rankedPlan()).map(\.id) == [inbox.id])
    }

    @Test func stoppedBlocksConsumeEstimateDotsOnlyAfterOneMinute() throws {
        let (engine, clock) = makeEngine()
        let task = try #require(engine.addTask(title: "Practice", userOverrideMinutes: 75))

        for seconds: TimeInterval in [59, 60, 600] {
            engine.launchFocus(on: task.id)
            clock.advance(by: seconds)
            #expect(engine.stopFocusSession()?.actualSeconds == seconds)
        }

        let pips = engine.effortPips(for: task)
        #expect(pips.map(\.kind) == [.partial(actualSeconds: 60), .partial(actualSeconds: 600), .remaining])
        #expect(pips.compactMap(\.partialFillFraction) == [0.04, 0.4])
        #expect(engine.sessions.count == 3)
    }

    @Test func dotsStayInTimeOrderAndCanExceedEstimate() throws {
        let store = InMemoryFocusStore()
        let (engine, clock) = makeEngine(store: store)
        let task = try #require(engine.addTask(title: "Practice", userOverrideMinutes: 25))
        engine.selectDuration(minutes: 35)
        for seconds: TimeInterval in [1_800, 600] {
            engine.launchFocus(on: task.id)
            clock.advance(by: seconds)
            #expect(engine.stopFocusSession()?.outcome == .interrupted)
        }
        engine.selectDuration(minutes: 5)
        engine.launchFocus(on: task.id)
        clock.advance(by: 300)
        #expect(engine.stopFocusSession()?.outcome == .completed)

        var snapshot = try #require(try store.load())
        snapshot.sessions.reverse()
        try store.save(snapshot)
        let (reloaded, _) = makeEngine(store: store)
        let pips = reloaded.effortPips(for: task)
        #expect(pips.map(\.kind) == [.partial(actualSeconds: 1_800), .partial(actualSeconds: 600), .completed])
        #expect(pips.compactMap(\.partialFillFraction) == [0.999, 0.4])
        #expect(reloaded.effortPips(for: task, includingInterruptedSessions: false).map(\.kind) == [.completed])
    }

    @Test func stoppedBlocksStayWithTheirRecurringOccurrence() throws {
        let (engine, clock) = makeEngine()
        let task = try #require(engine.addTask(
            title: "Daily practice", deadline: baseDate, userOverrideMinutes: 25, repeatRule: TaskRepeatRule(.daily)
        ))
        engine.launchFocus(on: task.id)
        clock.advance(by: 600)
        engine.stopFocusSession()
        engine.completeTask(task.id)
        let successor = try #require(engine.incompleteTasks.first)

        #expect(engine.effortPips(for: task).map(\.kind) == [.partial(actualSeconds: 600)])
        #expect(engine.effortPips(for: successor).map(\.kind) == [.remaining])
    }

    @Test func stoppedBlockAndElapsedAutomaticBlockEachUseOneEstimateDot() throws {
        let (engine, clock) = makeEngine()
        engine.settings = FocusSettings(endBehavior: .automaticBreak)
        let task = try #require(engine.addTask(title: "Practice", userOverrideMinutes: 75))
        engine.launchFocus(on: task.id)
        clock.advance(by: 600)
        engine.stopFocusSession()
        engine.launchFocus(on: task.id)
        clock.advance(by: 25 * 60)

        let expected: [EffortPip.Kind] = [.partial(actualSeconds: 600), .completed, .remaining]
        #expect(engine.sessions.map(\.outcome) == [.interrupted])
        #expect(engine.effortPips(for: task).map(\.kind) == expected)
        #expect(engine.liveActivitySnapshot()?.effortPips.map(\.kind) == expected)

        engine.tick()
        #expect(engine.sessions.map(\.outcome) == [.interrupted, .completed])
        #expect(engine.effortPips(for: task).map(\.kind) == expected)
        #expect(engine.liveActivitySnapshot()?.effortPips.map(\.kind) == expected)
    }
}
