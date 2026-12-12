import Foundation
import Testing
@testable import YishiCore

@MainActor
struct TaskFirstTimerTests {
    private let now = Date(timeIntervalSince1970: 1_765_171_200)

    @Test func openingUsesDefaultLengthAndDiscardLeavesNoSession() throws {
        let clock = ManualFocusClock(initialDate: now)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store, settings: FocusSettings(endBehavior: .keepCounting))
        let task = try #require(engine.addTask(title: "Report", userOverrideMinutes: 80))
        engine.launchFocus(on: task.id)
        clock.advance(by: 28 * 60)
        engine.stopFocusSession()
        let stored = try store.load()

        #expect(engine.openTimer(for: .task(task.id)) == .opened)
        #expect(engine.selectedDurationMinutes == 25)
        #expect(engine.activeSession == nil)
        engine.selectDuration(minutes: 18)
        engine.discardUnstartedTimer()
        #expect(engine.timerDraft == nil)
        #expect(engine.sessions.count == 1)
        #expect(try store.load() == stored)
    }

    @Test func switchingDoesNotEndPausedSessionUntilConfirmed() throws {
        let clock = ManualFocusClock(initialDate: now)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let first = try #require(engine.addTask(title: "First", userOverrideMinutes: 70))
        let second = try #require(engine.addTask(title: "Second"))
        #expect(engine.openTimer(for: .task(first.id)) == .opened)
        #expect(engine.selectedDurationMinutes == 25)
        engine.startFocus()
        clock.advance(by: 15)
        engine.pauseFocus()
        #expect(engine.openTimer(for: .task(first.id)) == .opened)
        #expect(engine.phase == .paused)
        #expect(engine.openTimer(for: .task(second.id)) == .requiresConfirmation)
        #expect(engine.sessions.isEmpty)
        #expect(engine.activeSession?.taskID == first.id)
        #expect(engine.openTimer(for: .task(second.id), replacingActive: true) == .opened)
        #expect(engine.sessions.first?.actualSeconds == 15)
        #expect(engine.activeSession == nil)
        #expect(engine.selectedDurationMinutes == 25)
        engine.startFocus()
        #expect(engine.activeSession?.taskID == second.id)
        #expect(engine.activeSession?.plannedSeconds == TimeInterval(25 * 60))
    }

    @Test func capturingAnotherTaskAndCompletingTheTimedTaskKeepTheSessionBound() throws {
        let clock = ManualFocusClock(initialDate: now)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let first = try #require(engine.addTask(title: "First"))
        engine.launchFocus(on: first.id)
        clock.advance(by: 60)
        _ = engine.addTask(title: "New")
        #expect(engine.activeSession?.taskID == first.id)
        #expect(engine.completeTask(first.id)?.isCompleted == true)
        #expect(engine.sessions.first?.taskID == first.id)
        #expect(engine.sessions.first?.actualSeconds == 60)
        #expect(engine.activeSession == nil)
        #expect(engine.activeUndoCompletion()?.taskID == first.id)
    }

    @Test func editingQueueHeadUpdatesTheActiveTimerTitleAndPersistsNotes() throws {
        let clock = ManualFocusClock(initialDate: now)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let queue = try #require(engine.addQueue(name: "Reading", cadence: .daily(targetMinutes: 30), firstItemTitle: "Book"))
        let item = try #require(queue.headItem)
        #expect(engine.openTimer(for: .queueItem(queueID: queue.id, itemID: item.id)) == .opened)
        engine.startFocus()
        engine.updateQueueItem(item.id, in: queue.id, title: " Article ", notes: " Chapter 4 ")
        #expect(engine.activeSession?.taskTitle == "Article")
        #expect(try store.load()?.queues.first?.headItem?.notes == "Chapter 4")
    }
}
