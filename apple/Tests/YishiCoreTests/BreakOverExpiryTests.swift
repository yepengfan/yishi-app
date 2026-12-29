import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite struct BreakOverExpiryTests {
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSinceReferenceDate: 820_000_000))
    private let store = InMemoryFocusStore()

    private func makeRunningEngine() throws -> (PomodoroEngine, TaskItem) {
        let engine = PomodoroEngine(
            clock: clock, store: store, settings: FocusSettings(focusMinutes: 2, breakMinutes: 3)
        )
        let task = try #require(engine.addTask(title: "Read", userOverrideMinutes: 50))
        engine.openTimer(for: .task(task.id))
        engine.startFocus()
        return (engine, task)
    }

    @Test func theNextTransitionIsTheEndOfTheTenMinutes() throws {
        let (engine, _) = try makeRunningEngine()
        let breakEnd = clock.now().addingTimeInterval(5 * 60)
        clock.set(breakEnd)
        engine.tick()
        #expect(engine.phase == .breakOver)
        let expiry = breakEnd.addingTimeInterval(PomodoroEngine.breakOverSeconds)
        #expect(engine.nextTransitionDate == expiry)

        clock.set(expiry.addingTimeInterval(-1))
        engine.tick()
        #expect(engine.phase == .breakOver)
        clock.set(expiry)
        engine.tick()
        #expect(engine.phase == .ready)
        #expect(engine.breakContext == nil)
        #expect(engine.nextTransitionDate == nil)
    }

    @Test func aBlockThatEndedOffscreenCountsBeforeAndAfterTheTick() throws {
        let (engine, task) = try makeRunningEngine()
        clock.advance(by: 60 * 60)
        #expect(engine.effectivePhase(at: clock.now()) == .ready)
        #expect(engine.effortPips(for: task).map(\.kind) == [.completed, .remaining])
        engine.tick()
        #expect(engine.effortPips(for: task).map(\.kind) == [.completed, .remaining])
        #expect(engine.sessions.map(\.actualSeconds) == [120])
        #expect(engine.sessions.first?.outcome == .completed)
        #expect(try store.load()?.timer == nil)
    }

    @Test func theClosingTimeIsKnownFromTheStartOfTheFocusBlock() throws {
        let (engine, _) = try makeRunningEngine()
        let closing = clock.now().addingTimeInterval(5 * 60 + PomodoroEngine.breakOverSeconds)
        #expect(engine.timerClosesAt == closing)
        engine.pauseFocus()
        #expect(engine.timerClosesAt == nil)
        engine.resumeFocus()
        clock.advance(by: 5 * 60)
        engine.tick()
        #expect(engine.timerClosesAt == closing)
        clock.set(closing)
        engine.tick()
        #expect(engine.timerClosesAt == nil)
    }

    @Test func aStoredBreakOverIsGoneAfterARelaunch() throws {
        let (engine, _) = try makeRunningEngine()
        clock.advance(by: 5 * 60)
        engine.tick()
        clock.advance(by: 10 * 60)
        let reopened = PomodoroEngine(clock: clock, store: store)
        #expect(reopened.phase == .ready)
        #expect(reopened.presentedTimerTarget == nil)
    }

    @Test func theTenMinutesCountFromTheSkip() throws {
        let (engine, _) = try makeRunningEngine()
        clock.advance(by: 3 * 60)
        engine.skipBreak()
        #expect(engine.phase == .breakOver)
        #expect(engine.remainingBreakSeconds() == 0)
        #expect(engine.nextTransitionDate == clock.now().addingTimeInterval(PomodoroEngine.breakOverSeconds))
        clock.advance(by: PomodoroEngine.breakOverSeconds)
        engine.tick()
        #expect(engine.phase == .ready)
    }

    @Test func startingWithinTheTenMinutesKeepsTheTask() throws {
        let (engine, task) = try makeRunningEngine()
        clock.advance(by: 14 * 60)
        engine.startFocus()
        #expect(engine.activeTimerTarget == .task(task.id))
        #expect(engine.phase == .focusing)
    }
}
