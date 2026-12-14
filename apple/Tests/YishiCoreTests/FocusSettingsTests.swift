import Foundation
import Testing
@testable import YishiCore

@MainActor
struct FocusSettingsTests {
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
