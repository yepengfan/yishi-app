import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("FocusLiveActivitySnapshot")
struct FocusLiveActivitySnapshotTests {
    private let baseDate = Date(timeIntervalSince1970: 1_765_171_200) // 2025-12-08 05:20:00 UTC

    @Test("All Live Activity phases use stable timer anchors, the expected tint and the same task link")
    func presentationAcrossPhases() throws {
        let (engine, clock) = makeEngine()
        let task = try #require(engine.addTask(title: "Activity presentation", estimatedPomodoros: 4))
        engine.startFocus()
        let focus = try #require(engine.liveActivitySnapshot())
        let end = baseDate.addingTimeInterval(25 * 60)
        let taskLink = "yishi://task-timer/\(task.id.uuidString)"
        #expect(focus.timer == .countdown(baseDate...end))
        #expect(focus.ring == .countdown(baseDate...end))
        #expect(focus.tint == .terracotta)
        #expect(focus.deepLinkURL?.absoluteString == taskLink)

        clock.advance(by: 60)
        engine.pauseFocus()
        let paused = try #require(engine.liveActivitySnapshot())
        #expect(paused.timer == .fixed("24:00"))
        #expect(paused.ring == .fixed(0.96))
        #expect(paused.tint == .terracotta)
        #expect(paused.deepLinkURL?.absoluteString == taskLink)
        engine.resumeFocus()

        clock.advance(by: 25 * 60)
        let overrun = focus.rendered(isStale: true, at: clock.now())
        #expect(overrun.timer == .elapsed(since: end))
        #expect(overrun.ring == .fixed(1))
        #expect(overrun.tint == .slate)
        #expect(overrun.deepLinkURL?.absoluteString == taskLink)

        _ = engine.logAndStartBreak()
        let rest = try #require(engine.liveActivitySnapshot())
        #expect(rest.timer == .countdown(rest.startedAt...rest.plannedEndAt))
        #expect(rest.ring == .countdown(rest.startedAt...rest.plannedEndAt))
        #expect(rest.tint == .slate)
        #expect(rest.deepLinkURL?.absoluteString == taskLink)

        let breakOver = rest.rendered(isStale: true, at: rest.plannedEndAt)
        #expect(breakOver.timer == .fixed("0:00"))
        #expect(breakOver.ring == .fixed(1))
        #expect(breakOver.tint == .slate)
        #expect(breakOver.deepLinkURL?.absoluteString == taskLink)
    }

    private func makeEngine(endBehavior: FocusEndBehavior = .keepCounting) -> (engine: PomodoroEngine, clock: ManualFocusClock) {
        let clock = ManualFocusClock(initialDate: baseDate)
        let engine = PomodoroEngine(
            clock: clock,
            store: InMemoryFocusStore(),
            settings: FocusSettings(endBehavior: endBehavior)
        )
        return (engine, clock)
    }

    @Test("Live Activity follows manual break and break over")
    func manualBreakSnapshot() {
        let (engine, clock) = makeEngine()
        _ = engine.addTask(title: "Ship Live Activity", estimatedPomodoros: 3)

        #expect(engine.liveActivitySnapshot() == nil)

        engine.startFocus()
        clock.advance(by: 25 * 60)
        engine.tick()
        #expect(engine.liveActivitySnapshot() != nil)

        _ = engine.logAndStartBreak()
        #expect(engine.phase == .breakTime)
        #expect(engine.liveActivitySnapshot()?.mode == .breakTime)

        engine.skipBreak()
        #expect(engine.phase == .breakOver)
        #expect(engine.liveActivitySnapshot()?.mode == .breakOver)
    }

    @Test("Stale automatic focus has both deadlines, even without a new app snapshot")
    func staleAutomaticFocusProjectsBreak() throws {
        let (engine, clock) = makeEngine(endBehavior: .automaticBreak)
        _ = engine.addTask(title: "Automatic break", estimatedPomodoros: 2)
        engine.startFocus()
        let initial = try #require(engine.liveActivitySnapshot())
        #expect(initial.automaticBreakEndAt == baseDate.addingTimeInterval(30 * 60))

        clock.advance(by: 25 * 60)
        #expect(initial.effectiveMode(isStale: true, at: clock.now()) == .breakTime)
        let projectedBreak = initial.rendered(isStale: true, at: clock.now())
        #expect(projectedBreak.target == initial.target)
        #expect(projectedBreak.tint == .slate)
        #expect(projectedBreak.timer == .countdown(initial.plannedEndAt...baseDate.addingTimeInterval(30 * 60)))
        #expect(engine.liveActivitySnapshot()?.mode == .breakTime)
        engine.tick()
        let rest = try #require(engine.liveActivitySnapshot())
        #expect(rest.mode == .breakTime)
        #expect(rest.autoTransitionDate == initial.automaticBreakEndAt)
        #expect(rest.completedPomodoros == 1)

        clock.advance(by: 5 * 60)
        #expect(initial.effectiveMode(isStale: true, at: clock.now()) == .breakOver)
        #expect(initial.rendered(isStale: true, at: clock.now()).timer == .fixed("0:00"))
        #expect(rest.effectiveMode(isStale: true, at: clock.now()) == .breakOver)
        #expect(engine.liveActivitySnapshot()?.mode == .breakOver)
    }

    @Test func interruptedEffortSurvivesLiveActivityDeadlineProjection() throws {
        let (engine, clock) = makeEngine(endBehavior: .automaticBreak)
        let task = try #require(engine.addTask(title: "Write", userOverrideMinutes: 75))
        engine.launchFocus(on: task.id)
        clock.advance(by: 600)
        engine.stopFocusSession()
        engine.launchFocus(on: task.id)

        let snapshot = try #require(engine.systemLiveActivitySnapshot())
        let decoded = try JSONDecoder().decode(FocusLiveActivitySnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(decoded.effortPips.map(\.kind) == [.partial(actualSeconds: 600), .active, .remaining])
        let onBreak = decoded.rendered(isStale: true, at: decoded.plannedEndAt)
        #expect(onBreak.effortPips.map(\.kind) == [.partial(actualSeconds: 600), .completed, .remaining])
    }

    @Test("Focusing snapshot exposes stable countdown interval across wall-clock ticks")
    func focusingIntervalIsStableAcrossTicks() {
        let (engine, clock) = makeEngine()
        _ = engine.addTask(title: "Design Live Activity", estimatedPomodoros: 4)

        engine.startFocus()
        let initial = engine.liveActivitySnapshot()
        #expect(initial != nil)
        #expect(initial?.mode == .focusing)
        #expect(initial?.taskTitle == "Design Live Activity")
        #expect(initial?.startedAt == baseDate)
        #expect(initial?.plannedEndAt == baseDate.addingTimeInterval(25 * 60))
        #expect(initial?.pausedRemainingSeconds == nil)
        #expect(initial?.pausedOverrunSeconds == nil)
        #expect(initial?.completedPomodoros == 0)
        #expect(initial?.estimatedPomodoros == 4)
        #expect(initial?.effortPips.map(\.kind) == [.active, .remaining, .remaining, .remaining])

        // Advancing 10 minutes while focusing must produce an equal snapshot (no redundant ActivityKit updates)
        clock.advance(by: 10 * 60)
        let later = engine.liveActivitySnapshot()
        #expect(later == initial)
    }

    @Test("Pause and resume shift countdown interval cleanly without losing active time")
    func pauseAndResumeSnapshotAccuracy() {
        let (engine, clock) = makeEngine()
        _ = engine.addTask(title: "Write widget tests", estimatedPomodoros: 2)

        engine.startFocus()
        clock.advance(by: 10 * 60) // 10m active, 15m remaining

        engine.pauseFocus()
        let paused = engine.liveActivitySnapshot()
        #expect(paused?.mode == .paused)
        #expect(paused?.pausedRemainingSeconds == TimeInterval(15 * 60))
        #expect(paused?.pausedOverrunSeconds == nil)
        #expect(paused?.isPausedInOverrun == false)
        #expect(paused?.formattedPausedTime == "15:00")
        #expect(paused?.autoTransitionDate == nil)

        // Stay paused for 7m; paused snapshot remains identical
        clock.advance(by: 7 * 60)
        #expect(engine.liveActivitySnapshot() == paused)

        // Resume at baseDate + 17m -> plannedEndAt should be baseDate + 32m, effective startedAt = baseDate + 7m
        engine.resumeFocus()
        let resumed = engine.liveActivitySnapshot()
        #expect(resumed?.mode == .focusing)
        #expect(resumed?.pausedRemainingSeconds == nil)
        #expect(resumed?.plannedEndAt == baseDate.addingTimeInterval(32 * 60))
        #expect(resumed?.startedAt == baseDate.addingTimeInterval(7 * 60))
        #expect(resumed?.plannedDuration == TimeInterval(25 * 60))
    }

    @Test("Flow overrun snapshot anchors plannedEndAt for count-up without + prefix")
    func overrunSnapshotAndPausedOverrun() {
        let (engine, clock) = makeEngine()
        _ = engine.addTask(title: "Deep focus block", estimatedPomodoros: 2)

        engine.startFocus()
        clock.advance(by: 30 * 60) // 25m planned + 5m overrun
        engine.tick()

        let overrun = engine.liveActivitySnapshot()
        #expect(overrun?.mode == .overrun)
        #expect(overrun?.tint == .slate)
        #expect(overrun?.plannedEndAt == baseDate.addingTimeInterval(25 * 60))
        #expect(overrun?.startedAt == baseDate)
        #expect(overrun?.autoTransitionDate == nil)

        // Pause during overrun -> formats elapsed overrun with NO '+' prefix
        engine.pauseFocus()
        let pausedOverrun = engine.liveActivitySnapshot()
        #expect(pausedOverrun?.mode == .paused)
        #expect(pausedOverrun?.isPausedInOverrun == true)
        #expect(pausedOverrun?.tint == .slate)
        #expect(pausedOverrun?.ring == .fixed(1))
        #expect(pausedOverrun?.pausedRemainingSeconds == nil)
        #expect(pausedOverrun?.pausedOverrunSeconds == TimeInterval(5 * 60))
        #expect(pausedOverrun?.formattedPausedTime == "05:00")
        #expect(pausedOverrun?.formattedPausedTime.contains("+") == false)
    }

    @Test("Stale focusing snapshot resolves to overrun style for suspended background handoff")
    func staleFocusingResolvesToOverrun() {
        let (engine, _) = makeEngine()
        _ = engine.addTask(title: "Background transition", estimatedPomodoros: 1)
        engine.startFocus()

        let focusing = engine.liveActivitySnapshot()
        #expect(focusing?.effectiveMode(isStale: false) == .focusing)
        #expect(focusing?.effectiveMode(isStale: true) == .overrun)
        #expect(focusing?.rendered(isStale: false, at: baseDate).tint == .terracotta)
        #expect(focusing?.rendered(isStale: true, at: baseDate).tint == .slate)
    }

    @Test("A long interrupted history fits in the Live Activity payload")
    func interruptedHistoryPayload() throws {
        let durations = (0..<800).map { 600 + TimeInterval($0) / 100 }
        let finished: [EffortPip.Kind] = [.completed] + durations.prefix(2).map { .partial(actualSeconds: $0) }
            + [.completed] + durations.dropFirst(2).map { .partial(actualSeconds: $0) }
        let snapshot = FocusLiveActivitySnapshot(
            sessionID: UUID(), taskTitle: "Deep focus block", mode: .focusing,
            startedAt: baseDate, plannedEndAt: baseDate.addingTimeInterval(1_500),
            automaticBreakEndAt: baseDate.addingTimeInterval(1_800),
            completedPomodoros: 2, partialEffort: .init(finished: finished), estimatedPomodoros: 804
        )
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(FocusLiveActivitySnapshot.self, from: data)
        #expect(data.count < 4_096)
        #expect(decoded.partialEffort?.visibleSeconds == Array(durations.prefix(4)))
        #expect(decoded.partialEffort?.count == 800)
        #expect(decoded.partialEffort?.totalSeconds == durations.reduce(0, +))
        #expect(decoded.effortPips.map(\.kind) == Array(finished.prefix(6)))
        #expect(decoded.remainingEffortDotCount == 1)
        #expect(decoded.hasMoreEffortDots)

        let onBreak = decoded.rendered(isStale: true, at: baseDate.addingTimeInterval(1_500))
        #expect(onBreak.mode == .breakTime)
        #expect(onBreak.effortPips.map(\.kind) == Array(finished.prefix(6)))
        #expect(onBreak.partialEffort == decoded.partialEffort)
        #expect(onBreak.remainingEffortDotCount == 1)
        #expect(onBreak.hasMoreEffortDots)
    }

    /// The state an activity started by the previous app version still carries after an update.
    @Test("A state from the previous version decodes and keeps the dots it showed")
    func previousVersionState() throws {
        let json = """
        {"sessionID":"11111111-1111-1111-1111-111111111111","taskTitle":"Report","mode":"focusing",
        "startedAt":786864000,"plannedEndAt":786865500,"automaticBreakEndAt":786865800,"completedPomodoros":2,
        "partialEffort":{"visibleSeconds":[600,900],"count":2,"totalSeconds":1500},"estimatedPomodoros":6}
        """
        let old = try JSONDecoder().decode(FocusLiveActivitySnapshot.self, from: Data(json.utf8))
        let finished: [EffortPip.Kind] = [
            .completed, .completed, .partial(actualSeconds: 600), .partial(actualSeconds: 900)
        ]
        #expect(old.effortPips.map(\.kind) == finished + [.active, .remaining])
        #expect(!old.hasMoreEffortDots)
        let onBreak = old.rendered(isStale: true, at: old.plannedEndAt)
        #expect(onBreak.completedPomodoros == 3)
        #expect(onBreak.effortPips.map(\.kind) == finished + [.completed, .remaining])

        let full = json.replacingOccurrences(of: #""completedPomodoros":2"#, with: #""completedPomodoros":7"#)
            .replacingOccurrences(of: "[600,900]", with: "[]")
        let overLimit = try JSONDecoder().decode(FocusLiveActivitySnapshot.self, from: Data(full.utf8))
        #expect(overLimit.effortPips.map(\.kind) == Array(repeating: .completed, count: 6))
        #expect(overLimit.hasMoreEffortDots)
    }

    @Test("Completing or interrupting returns nil and continuing focus updates sessionID and pips")
    func finishInterruptAndContinueTransitions() {
        let (engine, clock) = makeEngine()
        let secondTask = engine.addTask(title: "Second task", estimatedPomodoros: 2, select: false)
        _ = engine.addTask(title: "First task", estimatedPomodoros: 3, select: true)

        engine.startFocus()
        let firstSnapshot = engine.liveActivitySnapshot()
        #expect(firstSnapshot?.completedPomodoros == 0)

        // Switching task mid-session updates title and estimate
        if let secondTask {
            engine.selectTask(secondTask.id)
        }
        let switched = engine.liveActivitySnapshot()
        #expect(switched?.sessionID == firstSnapshot?.sessionID)
        #expect(switched?.taskTitle == "Second task")
        #expect(switched?.estimatedPomodoros == 2)

        // Interrupting returns nil
        _ = engine.finishSession(outcome: .interrupted)
        #expect(engine.liveActivitySnapshot() == nil)

        // Start -> overrun -> logAndContinueFocus creates a new sessionID with incremented completedPomodoros
        engine.startFocus()
        let beforeContinue = engine.liveActivitySnapshot()
        clock.advance(by: 28 * 60)
        engine.tick()

        _ = engine.logAndContinueFocus()
        let continued = engine.liveActivitySnapshot()
        #expect(continued != nil)
        #expect(continued?.mode == .focusing)
        #expect(continued?.sessionID != beforeContinue?.sessionID)
        #expect(continued?.completedPomodoros == 1)
        #expect(continued?.effortPips.map(\.kind) == [.completed, .active])

        // Completing task returns nil
        _ = engine.logAndCompleteTask()
        #expect(engine.liveActivitySnapshot() == nil)
    }
}
