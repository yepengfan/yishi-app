#if os(macOS)
import Foundation
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct MenuBarTimerLabelTests {
    private struct TimerFixture {
        let engine: PomodoroEngine
        let clock: ManualFocusClock
        let task: TaskItem
    }

    @Test
    func liveMenuBarLabelKeepsTimelineViewOutOfStatusItemRendering() {
        let engine = PomodoroEngine(store: InMemoryFocusStore())
        let label = YishiMenuBarTimerLabel(engine: engine)
        #expect(!String(reflecting: type(of: label.body)).contains("TimelineView"))
    }

    @Test(arguments: [
        (PomodoroPhase.ready, "timer"), (.focusing, "timer"), (.paused, "timer"),
        (.overrun, "timer"), (.breakTime, "cup.and.saucer"), (.breakOver, "cup.and.saucer"),
    ])
    func statusItemShowsTimerOrCup(phase: PomodoroPhase, symbol: String) {
        #expect(YishiMenuBarTimerLabel.statusSymbol(for: phase) == symbol)
    }

    @Test
    func readyShowsNextWhenDueAndEmptyOtherwise() throws {
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_765_171_200))
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        #expect(card(engine) == .empty)
        let task = try #require(engine.addTask(title: "Report", deadline: clock.now()))
        guard case .next(let entry) = card(engine) else {
            Issue.record("Expected the due task in the Next card")
            return
        }
        #expect(entry.task.id == task.id)
    }

    @Test
    func liveCardShowsFocusPauseBreakAndBreakOver() throws {
        let fixture = try startTimer(endBehavior: .automaticBreak)
        let (engine, task) = (fixture.engine, fixture.task)
        #expect(card(engine) == .timer(.focusing, .task(task)))
        engine.pauseFocus()
        #expect(card(engine) == .timer(.paused, .task(task)))
        engine.resumeFocus()
        fixture.clock.advance(by: 60)
        engine.tick()
        #expect(card(engine) == .timer(.breakTime, .task(task)))
        fixture.clock.advance(by: 60)
        engine.tick()
        #expect(card(engine) == .timer(.breakOver, .task(task)))
        #expect(card(engine).currentStep == nil)
    }

    @Test
    func overrunShowsCurrentStepAndPausingKeepsElapsedOverrunTime() throws {
        let fixture = try startTimer(endBehavior: .keepCounting)
        let engine = fixture.engine
        fixture.clock.advance(by: 70)
        engine.tick()
        guard case .timer(.overrun, .some) = card(engine) else {
            Issue.record("Expected the overrun card")
            return
        }
        #expect(card(engine).currentStep?.step.title == "Draft")
        engine.pauseFocus()
        fixture.clock.advance(by: 20)
        #expect(engine.menuBarCompactTimeText() == "00:10")
    }

    @Test
    func currentStepAdvancesAndLastStepAsksBeforeCompleting() throws {
        let fixture = try startTimer(endBehavior: .keepCounting)
        let (engine, task) = (fixture.engine, fixture.task)
        let first = try #require(card(engine).currentStep?.step)
        #expect(first.title == "Draft")
        #expect(!engine.checkStep(first.id, in: .task(task.id), offersUndo: true))
        let last = try #require(card(engine).currentStep?.step)
        #expect(last.title == "Review")
        engine.undoTaskStepCheck()
        #expect(card(engine).currentStep?.step.id == first.id)
        #expect(!engine.checkStep(first.id, in: .task(task.id), offersUndo: true))
        #expect(engine.checkStep(last.id, in: .task(task.id), offersUndo: true))
        #expect(card(engine).currentStep == nil)
        #expect(engine.activeTimerTarget == .task(task.id))
        #expect(engine.completeTaskWithDoneSteps(task.id)?.isCompleted == true)
        #expect(card(engine) == .empty)
    }

    private func card(_ engine: PomodoroEngine) -> MenuBarCardState {
        MenuBarCardState(engine: engine, next: engine.menuBarTaskSelection(calendar: .current).next)
    }

    private func startTimer(endBehavior: FocusEndBehavior) throws -> TimerFixture {
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_765_171_200))
        let engine = PomodoroEngine(
            clock: clock, store: InMemoryFocusStore(),
            settings: FocusSettings(focusMinutes: 1, breakMinutes: 1, endBehavior: endBehavior)
        )
        let task = try #require(engine.addTask(title: "Report", deadline: clock.now(), steps: [
            TaskStep(title: "Draft", order: 0), TaskStep(title: "Review", order: 1),
        ]))
        #expect(engine.startMenuBarTimer(for: task.id) == .opened)
        return TimerFixture(engine: engine, clock: clock, task: task)
    }
}
#endif
