import Foundation
import Testing
@testable import YishiCore

@MainActor
struct FocusTimerAccentTests {
    @Test func accentTracksTheProjectedFocusBreakAndNextBlock() throws {
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSinceReferenceDate: 0))
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        engine.settings = FocusSettings(focusMinutes: 2, breakMinutes: 3)
        let task = try #require(engine.addTask(title: "Task"))
        engine.openTimer(for: .task(task.id))
        #expect(engine.timerAccent(at: clock.now()) == .terracotta)

        engine.startFocus()
        #expect(engine.timerAccent(at: clock.now()) == .terracotta)
        clock.advance(by: 2 * 60)
        #expect(engine.effectivePhase(at: clock.now()) == .breakTime)
        #expect(engine.timerAccent(at: clock.now()) == .slate)

        clock.advance(by: 3 * 60)
        #expect(engine.effectivePhase(at: clock.now()) == .breakOver)
        #expect(engine.timerAccent(at: clock.now()) == .slate)

        engine.startFocus()
        #expect(engine.effectivePhase(at: clock.now()) == .focusing)
        #expect(engine.timerAccent(at: clock.now()) == .terracotta)
    }

    @Test func pausingPreservesTheAccentOfTheCurrentFocusLap() throws {
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSinceReferenceDate: 0))
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        engine.settings = FocusSettings(focusMinutes: 2, endBehavior: .keepCounting)
        let task = try #require(engine.addTask(title: "Task"))
        engine.openTimer(for: .task(task.id))
        engine.startFocus()
        engine.pauseFocus()
        #expect(engine.timerAccent(at: clock.now()) == .terracotta)

        engine.resumeFocus()
        clock.advance(by: 121)
        #expect(engine.effectivePhase(at: clock.now()) == .overrun)
        #expect(engine.timerAccent(at: clock.now()) == .slate)
        engine.tick()
        engine.pauseFocus()
        #expect(engine.phase == .paused)
        #expect(engine.timerAccent(at: clock.now()) == .slate)
    }
}
