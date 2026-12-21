import Foundation
import Testing
@testable import YishiCore

@MainActor
struct FocusSettingsTests {
    @Test func legacyFocusSettingsDecodeWithTimerAlertsEnabled() throws {
        let priorSettings = Data(#"{"focusMinutes":32,"breakMinutes":7,"endBehavior":"keepCounting"}"#.utf8)
        let decoded = try JSONDecoder().decode(FocusSettings.self, from: priorSettings)
        #expect(decoded == FocusSettings(focusMinutes: 32, breakMinutes: 7, endBehavior: .keepCounting, timerAlertsEnabled: true))
        #expect(decoded.timerAlertsEnabled)
        #expect(decoded.sleep == SleepSchedule())
    }

    @Test func editingOneSettingKeepsTheOthersAndItsLimits() {
        var settings = FocusSettings(focusMinutes: 40, timerAlertsEnabled: false)
        settings.sleep = SleepSchedule(bedtime: 30, wakeTime: 510)
        settings.breakMinutes = 90
        settings.focusMinutes = 0
        #expect(settings == FocusSettings(
            focusMinutes: 1, breakMinutes: 30, timerAlertsEnabled: false, sleep: SleepSchedule(bedtime: 30, wakeTime: 510)
        ))
    }

    private let date = Date(timeIntervalSinceReferenceDate: 0)

    @Test func runningFocusAnchorSurvivesReopeningAndExcludesPausedTime() throws {
        let clock = ManualFocusClock(initialDate: date)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let wallStart = date.addingTimeInterval(1_000.25)
        let task = try #require(engine.addTask(title: "Task"))
        #expect(engine.openTimer(for: .task(task.id)) == .opened)
        #expect(engine.activeFocusAnchor(relativeTo: wallStart) == nil)
        engine.startFocus()
        #expect(engine.activeFocusAnchor(relativeTo: wallStart) == wallStart)

        clock.advance(by: 2.375)
        #expect(engine.activeFocusAnchor(relativeTo: wallStart.addingTimeInterval(2.375)) == wallStart)
        engine.pauseFocus()
        clock.advance(by: 3.25)
        let wallResume = wallStart.addingTimeInterval(5.625)
        #expect(engine.activeFocusAnchor(relativeTo: wallResume) == nil)

        engine.resumeFocus()
        let resumedAnchor = wallStart.addingTimeInterval(3.25)
        #expect(engine.activeFocusAnchor(relativeTo: wallResume) == resumedAnchor)
        clock.advance(by: 0.625)
        #expect(engine.activeFocusAnchor(relativeTo: wallResume.addingTimeInterval(0.625)) == resumedAnchor)
    }

    @Test func taskDraftUsesDefaultAndStillAcceptsDialOverride() throws {
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: date), store: InMemoryFocusStore())
        let task = try #require(engine.addTask(title: "Task", userOverrideMinutes: 43))
        #expect(engine.openTimer(for: .task(task.id)) == .opened)
        #expect(engine.selectedDurationMinutes == 25)
        engine.selectDuration(minutes: 18)
        engine.startFocus()
        #expect(engine.activeSession?.plannedSeconds == TimeInterval(18 * 60))
    }

    @Test func lateTickRecordsPlannedFocusAndCountsDownFromTheDeadline() throws {
        let clock = ManualFocusClock(initialDate: date)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let task = try #require(engine.addTask(title: "Task"))
        engine.openTimer(for: .task(task.id))
        engine.startFocus()
        clock.advance(by: 27 * 60)
        engine.tick()
        #expect(engine.phase == .breakTime)
        #expect(engine.remainingBreakSeconds() == TimeInterval(3 * 60))
        let recorded = try #require(engine.sessions.first)
        #expect(recorded.outcome == .completed)
        #expect(recorded.actualSeconds == TimeInterval(25 * 60))
        #expect(recorded.endedAt == date.addingTimeInterval(25 * 60))
        engine.tick()
        #expect(engine.sessions.count == 1)
    }

    @Test func recurringTaskEffortAgreesWithBreakOverBeforeReconciliation() throws {
        let clock = ManualFocusClock(initialDate: date)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let task = try #require(engine.addTask(
            title: "Algorithm", userOverrideMinutes: 50, repeatRule: TaskRepeatRule(.daily)
        ))
        engine.openTimer(for: .task(task.id))
        engine.startFocus()
        clock.advance(by: 30 * 60)
        engine.tick()
        try #require(engine.phase == .breakOver)
        try #require(engine.effortPips(for: task).map(\.kind) == [.completed, .remaining])

        engine.startFocus()
        clock.advance(by: 30 * 60)

        // The mini timer reads effectivePhase while the row counts saved session records.
        try #require(engine.effectivePhase(at: clock.now()) == .breakOver)
        #expect(engine.phase == .focusing)
        #expect(try store.load()?.sessions.count == 1)
        #expect(engine.liveActivitySnapshot()?.completedPomodoros == 2)
        #expect(engine.effortPips(for: task).map(\.kind) == [.completed, .completed])

        engine.tick()
        #expect(engine.effortPips(for: task).map(\.kind) == [.completed, .completed])
        #expect(try store.load()?.sessions.map(\.outcome) == [.completed, .completed])
    }

    @Test func elapsedAutomaticBlockSurvivesRelaunchAndRecordsItsOriginalDeadlineOnce() throws {
        let clock = ManualFocusClock(initialDate: date.addingTimeInterval(0.375))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let fileURL = directory.appendingPathComponent("focus-store.json")
        defer { try? FileManager.default.removeItem(at: directory) }

        let engine = PomodoroEngine(clock: clock, store: LocalFocusStore(fileURL: fileURL))
        let task = try #require(engine.addTask(title: "Algorithm", repeatRule: TaskRepeatRule(.daily)))
        engine.openTimer(for: .task(task.id))
        engine.startFocus()
        clock.advance(by: 30 * 60)
        engine.tick()
        try #require(engine.completedPomodoroCount(for: task.id) == 1)
        engine.startFocus()
        let second = try #require(engine.activeSession)
        let deadline = try #require(second.countdownEnd)
        clock.advance(by: 31 * 60)

        let reopened = PomodoroEngine(clock: clock, store: LocalFocusStore(fileURL: fileURL))
        reopened.tick()
        #expect(reopened.phase == .breakOver)
        #expect(reopened.presentedTimerTarget == .task(task.id))
        #expect(reopened.completedPomodoroCount(for: task.id) == 2)
        let record = try #require(reopened.sessions.first { $0.id == second.sessionID })
        #expect(record.endedAt == deadline)
        #expect(record.actualSeconds == second.plannedSeconds)
        #expect(record.outcome == .completed)

        let openedAgain = PomodoroEngine(clock: clock, store: LocalFocusStore(fileURL: fileURL))
        openedAgain.tick()
        #expect(openedAgain.sessions.filter { $0.id == second.sessionID }.count == 1)
    }

    @Test func aRelaunchedPausedBlockKeepsItsElapsedTimeAndOriginalBreakSettings() throws {
        let clock = ManualFocusClock(initialDate: date)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(
            clock: clock, store: store, settings: FocusSettings(focusMinutes: 3, breakMinutes: 2)
        )
        let task = try #require(engine.addTask(title: "Algorithm"))
        engine.openTimer(for: .task(task.id))
        engine.startFocus()
        let active = try #require(engine.activeSession)
        clock.advance(by: 61)
        engine.pauseFocus()
        clock.advance(by: 600)

        let reopened = PomodoroEngine(
            clock: clock, store: store, settings: FocusSettings(focusMinutes: 5, breakMinutes: 5)
        )
        try #require(reopened.phase == .paused)
        #expect(reopened.activeSession?.sessionID == active.sessionID)
        #expect(reopened.remainingFocusSeconds() == 119)

        reopened.resumeFocus()
        let deadline = try #require(reopened.activeSession?.countdownEnd)
        clock.advance(by: 119)
        reopened.tick()
        #expect(reopened.phase == .breakTime)
        #expect(reopened.breakContext?.durationSeconds == 120)
        #expect(reopened.sessions.first?.endedAt == deadline)
        #expect(reopened.sessions.first?.actualSeconds == 180)
    }

    @Test func aRecordedActiveSessionIDDoesNotAddASecondCompletedDot() throws {
        let clock = ManualFocusClock(initialDate: date)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let task = try #require(engine.addTask(title: "Algorithm", userOverrideMinutes: 50))
        engine.openTimer(for: .task(task.id))
        engine.startFocus()
        let active = try #require(engine.activeSession)
        let deadline = try #require(active.countdownEnd)
        let saved = try store.load()
        var snapshot = try #require(saved)
        snapshot.sessions.append(FocusSession(
            id: active.sessionID, taskID: task.id, taskTitle: task.title,
            startedAt: active.startedAt, endedAt: deadline, plannedSeconds: active.plannedSeconds,
            actualSeconds: active.plannedSeconds, outcome: .completed
        ))
        try store.save(snapshot)
        clock.set(deadline)
        try engine.reloadStoredEntities()

        #expect(engine.effortPips(for: task).map(\.kind) == [.completed, .remaining])
        #expect(engine.liveActivitySnapshot()?.completedPomodoros == 1)
        engine.tick()
        #expect(engine.sessions.filter { $0.id == active.sessionID }.count == 1)
    }

    enum BlockEnding: CaseIterable {
        case automatic, stopEarly, stopAtDeadline
    }

    @Test(arguments: [25, 12], BlockEnding.allCases)
    func recurringTaskEffortAcrossMidnight(secondMinutes: Int, ending: BlockEnding) throws {
        let calendar = Calendar(identifier: .iso8601)
        let start = try #require(calendar.date(from: DateComponents(
            timeZone: .gmt, year: 2026, month: 12, day: 14, hour: 23, minute: 30
        )))
        let clock = ManualFocusClock(initialDate: start)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let task = try #require(engine.addTask(
            title: "Algorithm", userOverrideMinutes: 50, repeatRule: TaskRepeatRule(.daily), calendar: calendar
        ))
        engine.openTimer(for: .task(task.id))
        engine.startFocus()
        clock.advance(by: 30 * 60)
        engine.tick()
        try #require(engine.phase == .breakOver)
        #expect(engine.effortPips(for: task).map(\.kind) == [.completed, .remaining])

        if secondMinutes != 25 {
            let other = try #require(engine.addTask(title: "Other", select: false))
            engine.openTimer(for: .task(other.id))
            engine.openTimer(for: .task(task.id))
            engine.selectDuration(minutes: secondMinutes)
        }
        engine.startFocus()
        try #require(engine.activeSession?.plannedSeconds == TimeInterval(secondMinutes * 60))

        clock.advance(by: TimeInterval((secondMinutes - (ending == .stopEarly ? 1 : 0)) * 60))
        switch ending {
        case .stopEarly:
            let stopped = try #require(engine.stopFocusSession())
            #expect(stopped.outcome == .interrupted)
        case .stopAtDeadline:
            let stopped = try #require(engine.stopFocusSession())
            #expect(stopped.outcome == .completed)
            #expect(engine.phase == .breakTime)
        case .automatic:
            engine.tick()
            #expect(engine.phase == .breakTime)
            #expect(engine.sessions.last?.outcome == .completed)
        }
        let expectedCount = ending == .stopEarly ? 1 : 2
        let reloaded = PomodoroEngine(clock: clock, store: store)
        #expect(reloaded.sessions.count == 2)
        #expect(reloaded.completedPomodoroCount(for: task.id) == expectedCount)
        reloaded.completeTask(task.id)
        let successor = try #require(reloaded.tasks.first { $0.recurrencePredecessorID == task.id })
        #expect(reloaded.completedPomodoroCount(for: successor.id) == 0)
        #expect(reloaded.completedPomodoroCount(for: task.id) == expectedCount)
    }

    @Test func queueDefaultAndNextBlockKeepTheExactItem() throws {
        let clock = ManualFocusClock(initialDate: date)
        let engine = PomodoroEngine(
            clock: clock, store: InMemoryFocusStore(), settings: FocusSettings(focusMinutes: 2, breakMinutes: 1)
        )
        let queue = try #require(engine.addQueue(name: "Backlog", cadence: .daily(targetMinutes: 30), firstItemTitle: "Read"))
        let item = try #require(queue.headItem)
        let target = TimerTarget.queueItem(queueID: queue.id, itemID: item.id)
        #expect(engine.openTimer(for: target) == .opened)
        #expect(engine.selectedDurationMinutes == 2)
        engine.startFocus()
        clock.advance(by: 3 * 60)
        engine.tick()
        #expect(engine.phase == .breakOver)
        #expect(engine.presentedTimerTarget == target)
        #expect(engine.sessions.first?.queueItemID == item.id)
        #expect(engine.queues.first?.headItem?.spentSeconds == TimeInterval(2 * 60))

        engine.startFocus()
        #expect(engine.activeTimerTarget == target)
        #expect(engine.activeSession?.plannedSeconds == TimeInterval(2 * 60))
    }

    @Test func runningBlockKeepsItsSettingsAndNextBlockUsesEdits() throws {
        let clock = ManualFocusClock(initialDate: date)
        let engine = PomodoroEngine(
            clock: clock, store: InMemoryFocusStore(), settings: FocusSettings(focusMinutes: 2, breakMinutes: 3)
        )
        let task = try #require(engine.addTask(title: "Task"))
        engine.openTimer(for: .task(task.id))
        engine.startFocus()
        engine.settings = FocusSettings(focusMinutes: 1, breakMinutes: 2, endBehavior: .keepCounting)

        clock.advance(by: 2 * 60)
        engine.tick()
        #expect(engine.phase == .breakTime)
        #expect(engine.remainingBreakSeconds() == TimeInterval(3 * 60))
        engine.skipBreak()
        engine.startFocus()
        #expect(engine.activeSession?.plannedSeconds == TimeInterval(60))

        clock.advance(by: 90)
        engine.tick()
        #expect(engine.phase == .overrun)
        #expect(engine.displayTimeText() == "00:30")
        #expect(engine.sessions.count == 1)

        let record = try #require(engine.logAndStartBreak())
        #expect(record.actualSeconds == TimeInterval(90))
        #expect(engine.remainingBreakSeconds() == TimeInterval(2 * 60))
    }

    @Test func settingRangesMatchTheDialAndBreakLimits() {
        #expect(FocusSettings() == FocusSettings(focusMinutes: 25, breakMinutes: 5, endBehavior: .automaticBreak))
        #expect(FocusSettings(focusMinutes: -1, breakMinutes: 100).focusMinutes == 1)
        #expect(FocusSettings(focusMinutes: -1, breakMinutes: 100).breakMinutes == 30)
        #expect(FocusSettings(focusMinutes: 100, breakMinutes: -1).focusMinutes == 60)
        #expect(FocusSettings(focusMinutes: 100, breakMinutes: -1).breakMinutes == 1)
    }

    @Test func continuingOvertimeUsesTheUpdatedDefault() throws {
        let clock = ManualFocusClock(initialDate: date)
        let engine = PomodoroEngine(
            clock: clock, store: InMemoryFocusStore(),
            settings: FocusSettings(focusMinutes: 2, endBehavior: .keepCounting)
        )
        let task = try #require(engine.addTask(title: "Task"))
        engine.openTimer(for: .task(task.id))
        engine.startFocus()
        engine.settings = FocusSettings(focusMinutes: 7, endBehavior: .keepCounting)
        clock.advance(by: 150)
        engine.tick()
        engine.logAndContinueFocus()
        #expect(engine.activeSession?.plannedSeconds == TimeInterval(7 * 60))
        #expect(engine.activeTimerTarget == .task(task.id))
    }

    @Test func closingTheBreakTargetReturnsToReadyAndPreservesTheSession() throws {
        let clock = ManualFocusClock(initialDate: date)
        let engine = PomodoroEngine(
            clock: clock, store: InMemoryFocusStore(), settings: FocusSettings(focusMinutes: 1, breakMinutes: 1)
        )
        let first = try #require(engine.addTask(title: "First"))
        let next = try #require(engine.addTask(title: "Next", select: false))
        engine.openTimer(for: .task(first.id))
        engine.startFocus()
        clock.advance(by: 60)
        engine.tick()
        engine.completeTask(first.id)

        #expect(engine.phase == .ready)
        #expect(engine.breakContext == nil)
        #expect(engine.sessions.map(\.taskID) == [first.id])
        engine.startFocus()
        #expect(engine.activeTimerTarget == .task(next.id))
    }
}
