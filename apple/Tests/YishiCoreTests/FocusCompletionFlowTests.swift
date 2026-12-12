import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("FocusCompletionFlow")
struct FocusCompletionFlowTests {
    private let referenceDate = Date(timeIntervalSince1970: 1_765_171_200)

    @Test("stopFocusSession records actual time, keeps task open, and inspects it for Planning return")
    func stopFocusSessionKeepsTaskOpenAndInspectsIt() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        guard let task = engine.addTask(
            title: "Active work",
            importanceScore: 0.80,
            deadline: referenceDate.addingTimeInterval(16 * 3600),
            userOverrideMinutes: 100
        ) else {
            Issue.record("Expected task creation")
            return
        }

        engine.launchFocus(on: task.id)
        clock.advance(by: 12 * 60)
        let recorded = engine.stopFocusSession()

        #expect(recorded != nil)
        #expect(recorded?.outcome == .interrupted)
        #expect(recorded?.actualSeconds == TimeInterval(12 * 60))
        #expect(engine.phase == .ready)
        #expect(engine.tasks.first(where: { $0.id == task.id })?.isCompleted == false)
        #expect(engine.inspectedTaskID == task.id)
    }

    @Test("completeFocusedTask finishes active or ready task, advances Next #1, and clears inspection")
    func completeFocusedTaskFinishesSessionAndAdvancesNext() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        guard let q1 = engine.addTask(
            title: "Urgent Q1",
            importanceScore: 0.85,
            deadline: referenceDate.addingTimeInterval(10 * 3600),
            userOverrideMinutes: 120
        ),
        let q2 = engine.addTask(
            title: "Next Q2",
            importanceScore: 0.72,
            deadline: referenceDate.addingTimeInterval(72 * 3600),
            userOverrideMinutes: 50,
            select: false
        ) else {
            Issue.record("Expected tasks to be created")
            return
        }

        engine.launchFocus(on: q1.id)
        clock.advance(by: 18 * 60)
        let completed = engine.completeFocusedTask()

        #expect(completed?.id == q1.id)
        #expect(engine.phase == .ready)
        #expect(engine.tasks.first(where: { $0.id == q1.id })?.isCompleted == true)
        #expect(abs(engine.actualMinutes(for: q1.id) - 18.0) < 0.01)
        #expect(engine.selectedTaskID == q2.id)
        #expect(engine.inspectedTaskID == nil)

        // Completing while in .ready (no active session) also marks current task done cleanly
        let completedSecond = engine.completeFocusedTask()
        #expect(completedSecond?.id == q2.id)
        #expect(engine.tasks.first(where: { $0.id == q2.id })?.isCompleted == true)
        #expect(engine.rankedPlan().isEmpty)
        #expect(engine.selectedTaskID == nil)
        #expect(engine.selectedTask == nil)
    }

    @Test("Completing the last open task while actively focusing clears selectedTask and startFocus never reuses it")
    func completingLastOpenTaskClearsSelection() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        guard let onlyTask = engine.addTask(title: "Only open task") else {
            Issue.record("Expected task creation")
            return
        }

        engine.launchFocus(on: onlyTask.id)
        clock.advance(by: 10 * 60)
        _ = engine.completeFocusedTask()

        #expect(engine.selectedTaskID == nil)
        #expect(engine.selectedTask == nil)

        engine.startFocus()
        #expect(engine.phase == .ready)
        #expect(engine.activeSession == nil)
    }

    @Test("Completing active task from Planning during a session then stopping re-picks next open task or nil")
    func completingDuringSessionThenStoppingRepicksSelection() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        guard let taskA = engine.addTask(title: "Task A"),
              let taskB = engine.addTask(title: "Task B", select: false) else {
            Issue.record("Expected tasks to be created")
            return
        }

        engine.launchFocus(on: taskA.id)
        clock.advance(by: 5 * 60)
        // Complete taskA from Planning while its focus session is still running
        engine.completeTask(taskA.id)
        _ = engine.stopFocusSession()

        #expect(engine.selectedTaskID == taskB.id)
        #expect(engine.selectedTask?.isCompleted == false)
        #expect(engine.inspectedTaskID == nil)

        // Same case when taskB is the last open task
        engine.launchFocus(on: taskB.id)
        clock.advance(by: 5 * 60)
        engine.completeTask(taskB.id)
        _ = engine.stopFocusSession()

        #expect(engine.selectedTaskID == nil)
        #expect(engine.selectedTask == nil)
        #expect(engine.inspectedTaskID == nil)
    }

    @Test("Default PomodoroEngine launch starts cleanly empty without injecting demo seed data or fake fallback tasks")
    func defaultLaunchStartsEmptyAndStartFocusIsNoOpWhenEmpty() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())

        #expect(engine.tasks.isEmpty)
        #expect(engine.sessions.isEmpty)
        #expect(engine.selectedTaskID == nil)

        engine.startFocus()
        #expect(engine.phase == .ready)
        #expect(engine.activeSession == nil)
        #expect(engine.tasks.isEmpty)
    }

    @Test("launchFocus mid-session on another task logs previous session and starts fresh on new task")
    func launchFocusMidSessionSwitchesTasksCleanly() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        guard let taskA = engine.addTask(title: "Task A", userOverrideMinutes: 100),
              let taskB = engine.addTask(title: "Task B", userOverrideMinutes: 50, select: false) else {
            Issue.record("Expected tasks to be created")
            return
        }

        engine.launchFocus(on: taskA.id)
        clock.advance(by: 10 * 60)

        // Calling launchFocus on the same task keeps running uninterrupted with no duplicate session
        engine.launchFocus(on: taskA.id)
        #expect(engine.sessions.isEmpty)
        #expect(engine.activeSession?.taskID == taskA.id)

        // Switching to taskB logs taskA's 10m interrupted session and begins fresh focus on taskB
        engine.launchFocus(on: taskB.id)
        #expect(engine.sessions.count == 1)
        #expect(engine.sessions[0].taskID == taskA.id)
        #expect(engine.sessions[0].outcome == .interrupted)
        #expect(engine.sessions[0].actualSeconds == TimeInterval(10 * 60))
        #expect(engine.phase == .focusing)
        #expect(engine.selectedTaskID == taskB.id)
        #expect(engine.activeSession?.taskID == taskB.id)
        #expect(engine.elapsedFocusSeconds() == 0)
    }

    @Test("effortPips reflects DurationEstimator historical baseline P80 when no override is set")
    func effortPipsUsesHistoricalBaseline() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(
            clock: clock, store: InMemoryFocusStore(), settings: FocusSettings(endBehavior: .keepCounting)
        )

        for idx in 1...3 {
            guard let hist = engine.addTask(title: "Historical \(idx)") else {
                Issue.record("Expected historical task")
                return
            }
            engine.launchFocus(on: hist.id)
            clock.advance(by: TimeInterval(75 * 60))
            engine.tick()
            _ = engine.logAndCompleteTask()
        }

        guard let freshTask = engine.addTask(title: "Baseline estimated task") else {
            Issue.record("Expected fresh task")
            return
        }
        // Historical P80 = 75m -> 3 Pomodoros -> 3 remaining pips
        #expect(engine.estimate(for: freshTask).source == .historicalBaseline)
        #expect(engine.effortPips(for: freshTask).map(\.kind) == [.remaining, .remaining, .remaining])
    }

    @Test("Completed tasks sort newest-first and restoreTask returns task to active radar keeping logged minutes")
    func completedTasksRecencyAndRestore() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        guard let first = engine.addTask(
            title: "Older completed",
            importanceScore: 0.72,
            deadline: referenceDate.addingTimeInterval(48 * 3600),
            userOverrideMinutes: 50
        ),
        let second = engine.addTask(
            title: "Newer completed",
            importanceScore: 0.85,
            deadline: referenceDate.addingTimeInterval(14 * 3600),
            userOverrideMinutes: 120,
            select: false
        ) else {
            Issue.record("Expected tasks to be created")
            return
        }

        engine.launchFocus(on: first.id)
        clock.advance(by: 12 * 60)
        _ = engine.completeFocusedTask()
        let firstNotice = engine.pendingUndoCompletion
        #expect(firstNotice?.taskID == first.id)

        clock.advance(by: 30 * 60)
        engine.launchFocus(on: second.id)
        clock.advance(by: 18 * 60)
        _ = engine.completeFocusedTask()

        #expect(engine.rankedPlan().isEmpty)
        #expect(engine.selectedTaskID == nil)
        #expect(engine.completedTasksSortedByRecency.map(\.id) == [second.id, first.id])
        #expect(engine.pendingUndoCompletion?.taskID == second.id)

        // Dismissing a stale notice ID must not clear the current notice
        if let firstNotice {
            engine.dismissPendingUndoCompletion(id: firstNotice.id)
        }
        #expect(engine.pendingUndoCompletion?.taskID == second.id)

        // Restoring returns task to active radar, selects it since selectedTaskID was nil, and preserves sessions
        let restored = engine.restoreTask(second.id)
        #expect(restored?.id == second.id)
        #expect(restored?.isCompleted == false)
        #expect(restored?.completedAt == nil)
        #expect(engine.selectedTaskID == second.id)
        #expect(engine.pendingUndoCompletion == nil)
        #expect(engine.rankedPlan().map(\.id) == [second.id])
        #expect(abs(engine.actualMinutes(for: second.id) - 18.0) < 0.01)
        #expect(engine.completedTasksSortedByRecency.map(\.id) == [first.id])

        // Completing directly from Planning returns the completed task and sets pending undo
        let completedAgain = engine.completeTask(second.id)
        #expect(completedAgain?.id == second.id)
        #expect(completedAgain?.isCompleted == true)
        #expect(engine.pendingUndoCompletion?.taskID == second.id)
    }

    @Test("Pending undo completion expires strictly by elapsed wall-clock time even without view timers")
    func pendingUndoCompletionExpiresByWallClockTime() {
        let clock = ManualFocusClock(initialDate: referenceDate)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        guard let task = engine.addTask(title: "Timed undo check") else {
            Issue.record("Expected task creation")
            return
        }

        _ = engine.completeTask(task.id)
        #expect(engine.activeUndoCompletion()?.taskID == task.id)

        // Still active at +1.5s with 2.0s remaining
        clock.advance(by: 1.5)
        let midNotice = engine.activeUndoCompletion()
        #expect(midNotice?.taskID == task.id)
        #expect(abs((midNotice?.remainingDisplaySeconds(at: clock.now()) ?? 0) - 2.0) < 0.001)

        // Expired once 3.5s elapses (e.g. user switched tabs or returned later)
        clock.advance(by: 2.0)
        #expect(engine.activeUndoCompletion() == nil)

        engine.purgeExpiredUndoCompletion()
        #expect(engine.pendingUndoCompletion == nil)
    }
}
