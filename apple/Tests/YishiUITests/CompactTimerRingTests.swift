import Foundation
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct CompactTimerRingTests {
    @Test
    func focusStartsFullAndPauseFreezesAndDimsTheRing() throws {
        let (engine, clock) = try startTimer()
        #expect(state(engine).fraction == 1)
        #expect(state(engine).accent == .terracotta)
        clock.advance(by: 30)
        #expect(state(engine).fraction == 0.5)
        #expect(state(engine).opacity == 1)
        #expect(state(engine).accessibilitySummary(locale: .init(identifier: "en")) == "Remaining time: 30 seconds")

        engine.pauseFocus()
        clock.advance(by: 60)
        #expect(state(engine).fraction == 0.5)
        #expect(state(engine).accent == .terracotta)
        #expect(state(engine).opacity < 1)
        #expect(!state(engine).breathes(reduceMotion: false))
        #expect(state(engine).accessibilitySummary(locale: .init(identifier: "en"))
            == "Paused. Remaining time: 30 seconds")

        engine.resumeFocus()
        clock.advance(by: 15)
        #expect(state(engine).fraction == 0.25)
        #expect(state(engine).opacity == 1)
    }

    @Test
    func breakStartsFullAndBreathesOnlyAfterItEndsWithMotionEnabled() throws {
        let (engine, clock) = try startTimer()
        clock.advance(by: 60)
        #expect(state(engine).fraction == 1)
        #expect(state(engine).accent == .slate)
        #expect(!state(engine).breathes(reduceMotion: false))

        clock.advance(by: 30)
        #expect(state(engine).fraction == 0.5)
        #expect(state(engine).remainingSeconds == 30)

        clock.advance(by: 30)
        let finished = state(engine)
        #expect(finished.fraction == 0)
        #expect(finished.accent == .slate)
        #expect(finished.remainingSeconds == 0)
        #expect(finished.breathes(reduceMotion: false))
        #expect(!finished.breathes(reduceMotion: true))
    }

    @Test
    func overtimePreservesTheSlateLapAndAnnouncesBothTimes() throws {
        let (engine, clock) = try startTimer(endBehavior: .keepCounting)
        clock.advance(by: 60)
        #expect(state(engine).fraction == 0)
        #expect(state(engine).accessibilitySummary(locale: .init(identifier: "en"))
            == "Remaining time: 0 seconds. Overtime: 0 seconds")

        clock.advance(by: 30)
        let overtime = state(engine)
        #expect(overtime.fraction == 0.5)
        #expect(overtime.accent == .slate)
        #expect(overtime.remainingSeconds == 0)
        #expect(overtime.accessibilitySummary(locale: .init(identifier: "en"))
            == "Remaining time: 0 seconds. Overtime: 30 seconds")

        engine.pauseFocus()
        clock.advance(by: 60)
        #expect(state(engine).fraction == 0.5)
        #expect(state(engine).accent == .slate)
        #expect(state(engine).opacity < 1)
        #expect(state(engine).overtimeSeconds == 30)
        #expect(state(engine).accessibilitySummary(locale: .init(identifier: "en"))
            == "Paused. Remaining time: 0 seconds. Overtime: 30 seconds")

        engine.resumeFocus()
        clock.advance(by: 60)
        #expect(state(engine).fraction == 1)
    }

    private func state(_ engine: PomodoroEngine) -> CompactTimerRingState {
        CompactTimerRingState(engine: engine, now: engine.currentDate)
    }

    private func startTimer(endBehavior: FocusEndBehavior = .automaticBreak) throws -> (PomodoroEngine, ManualFocusClock) {
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_765_171_200))
        let engine = PomodoroEngine(
            clock: clock, store: InMemoryFocusStore(),
            settings: FocusSettings(focusMinutes: 1, breakMinutes: 1, endBehavior: endBehavior)
        )
        let task = try #require(engine.addTask(title: "Report"))
        engine.openTimer(for: .task(task.id))
        engine.selectDuration(minutes: 1)
        engine.startFocus()
        return (engine, clock)
    }
}
