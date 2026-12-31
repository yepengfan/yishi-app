import Foundation
import Testing
@testable import YishiCore

/// A 50-minute timer that keeps counting, started at 13:00 UTC.
@MainActor
struct SessionTimeFixture {
    let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_800_018_000))
    let store = InMemoryFocusStore()
    let engine: PomodoroEngine
    let start: Date

    init() {
        start = clock.now()
        engine = PomodoroEngine(clock: clock, store: store, settings: FocusSettings(focusMinutes: 50, endBehavior: .keepCounting))
    }

    func startTask(_ title: String = "Report") throws -> TaskItem {
        let task = try #require(engine.addTask(title: title))
        #expect(engine.startTimer(for: .task(task.id)) == .opened)
        return task
    }

    func run(minutes: Double) {
        clock.advance(by: minutes * 60)
        engine.tick()
    }

    func minute(_ value: Double) -> Date { start.addingTimeInterval(value * 60) }

    static func session(
        start: Date, minutes: Double, planned: Double = 50, active: Double? = nil, outcome: SessionOutcome = .completed,
        task: UUID = UUID(), pauses: [FocusPause]? = nil
    ) -> FocusSession {
        FocusSession(
            taskID: task, taskTitle: "Report", startedAt: start, endedAt: start.addingTimeInterval(minutes * 60),
            plannedSeconds: planned * 60, actualSeconds: (active ?? minutes) * 60, outcome: outcome, pauses: pauses
        )
    }
}

@MainActor
@Suite("Question about a long overrun")
struct LongOverrunTests {
    private let fixture = SessionTimeFixture()
    private var engine: PomodoroEngine { fixture.engine }

    @Test func asksFromExactlySixtyMinutes() throws {
        _ = try fixture.startTask()
        fixture.clock.advance(by: 110 * 60 - 1)
        engine.tick()
        #expect(engine.longOverrun() == nil)
        fixture.clock.advance(by: 1)
        let overrun = try #require(engine.longOverrun())
        #expect(overrun.session.actualSeconds == 110 * 60)
        #expect(overrun.overrunSeconds == 3600)
    }

    @Test func pausedTimeDoesNotCountAndAPausedTimerIsAskedToo() throws {
        _ = try fixture.startTask()
        fixture.run(minutes: 60)
        engine.pauseFocus()
        fixture.run(minutes: 600)
        #expect(engine.longOverrun() == nil)
        engine.resumeFocus()
        fixture.run(minutes: 50)
        engine.pauseFocus()
        fixture.run(minutes: 30)
        let overrun = try #require(engine.longOverrun())
        #expect(overrun.session.actualSeconds == 110 * 60)
        #expect(overrun.session.endedAt == fixture.minute(710))
        #expect(overrun.endRange == fixture.minute(1)...fixture.minute(710))
    }

    @Test func theAutomaticBreakNeverAsks() throws {
        engine.settings = FocusSettings(focusMinutes: 50)
        _ = try fixture.startTask()
        fixture.clock.advance(by: 300 * 60)
        #expect(engine.longOverrun() == nil)
        let session = try #require(engine.sessions.first)
        #expect(session.actualSeconds == 3000)
        #expect(session.outcome == .completed)
    }

    @Test func theRecordEqualsTheFrozenChoiceWhateverHappensNext() throws {
        let task = try fixture.startTask()
        fixture.run(minutes: 225)
        let overrun = try #require(engine.longOverrun())
        fixture.run(minutes: 3)
        engine.record(overrun, ending: .recorded) { engine.logAndContinueFocus() }
        #expect(engine.sessions.map(\.actualSeconds) == [225 * 60])
        #expect(engine.sessions.first?.endedAt == fixture.minute(225))
        #expect(engine.activeSession?.startedAt == fixture.minute(228))
        #expect(engine.activeSession?.taskID == task.id)
        #expect(engine.phase == .focusing)
    }

    @Test func aChoiceForATimerThatIsGoneDoesNothing() throws {
        _ = try fixture.startTask()
        fixture.run(minutes: 225)
        let overrun = try #require(engine.longOverrun())
        engine.stopFocusSession()
        engine.startFocus()
        fixture.run(minutes: 5)
        engine.record(overrun, ending: .planned) { engine.stopFocusSession() }
        #expect(engine.sessions.count == 1)
        #expect(engine.isFocusActive)
    }

    @Test func theChoiceDoesNotReachTheNextSession() throws {
        _ = try fixture.startTask()
        fixture.run(minutes: 225)
        let overrun = try #require(engine.longOverrun())
        engine.record(overrun, ending: .planned) { engine.logAndContinueFocus() }
        fixture.run(minutes: 20)
        engine.stopFocusSession()
        #expect(engine.sessions.map(\.actualSeconds) == [3000, 1200])
    }

    @Test func completingTheTaskKeepsNowAsItsCompletionTime() throws {
        let task = try fixture.startTask()
        fixture.run(minutes: 225)
        let overrun = try #require(engine.longOverrun())
        engine.record(overrun, ending: .planned) { engine.completeTask(task.id) }
        #expect(engine.sessions.first?.endedAt == fixture.minute(50))
        #expect(engine.tasks.first?.completedAt == fixture.minute(225))
    }

    @Test func aQueueItemGetsTheChosenTime() throws {
        let queue = try #require(engine.addQueue(name: "Books", cadence: .daily(targetMinutes: 60), firstItemTitle: "DDIA"))
        let item = try #require(engine.queues.first?.items.first)
        engine.startTimer(for: .queueItem(queueID: queue.id, itemID: item.id))
        fixture.run(minutes: 225)
        let overrun = try #require(engine.longOverrun())
        engine.record(overrun, ending: .planned) { engine.stopFocusSession() }
        #expect(engine.queues.first?.items.first?.spentSeconds == 3000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let evaluation = BudgetedQueueEngine.evaluate(
            queue: try #require(engine.queues.first), sessions: engine.sessions, now: fixture.clock.now(), calendar: calendar
        )
        #expect(evaluation.cycleSpentMinutes == 50)
    }
}

@MainActor
@Suite("Length and kind of a corrected session")
struct SessionEndTests {
    private let start = Date(timeIntervalSince1970: 1_800_018_000)
    private func minute(_ value: Double) -> Date { start.addingTimeInterval(value * 60) }
    private func pause(_ from: Double, _ to: Double) -> FocusPause { FocusPause(startedAt: minute(from), endedAt: minute(to)) }

    @Test func thePlanGivesExactlyThePlan() {
        let session = SessionTimeFixture.session(start: start, minutes: 225).ending(.planned)
        #expect(session.actualSeconds == 3000)
        #expect(session.endedAt == minute(50))
        #expect(session.outcome == .completed)
    }

    @Test func pausesBeforeTheEndMoveItBack() {
        let pauses = [pause(10, 20), pause(40, 70), pause(200, 210)]
        let session = SessionTimeFixture.session(start: start, minutes: 225, active: 175, pauses: pauses)
        let planned = session.ending(.planned)
        #expect(planned.actualSeconds == 3000)
        #expect(planned.endedAt == minute(90))
        #expect(session.ending(.at(minute(80))).actualSeconds == 40 * 60)
        #expect(session.ending(.at(minute(55))).actualSeconds == 30 * 60)
        // The pauses after a chosen end count again when the end moves back out.
        #expect(planned.ending(.at(minute(225))).actualSeconds == 175 * 60)
    }

    @Test func anOldRecordKeepsItsWholePauseBeforeTheEnd() {
        let session = SessionTimeFixture.session(start: start, minutes: 225, active: 195)
        #expect(session.ending(.planned).endedAt == minute(80))
        #expect(session.ending(.planned).actualSeconds == 3000)
        #expect(session.ending(.at(minute(100))).actualSeconds == 70 * 60)
        #expect(session.ending(.at(minute(20))).actualSeconds == 60)
    }

    @Test func wholeSecondsFromTheDataFileAreNotAPause() {
        // The file rounds the start and the end, but not the length.
        let session = FocusSession(
            taskID: UUID(), taskTitle: "Report", startedAt: start, endedAt: minute(225).addingTimeInterval(1),
            plannedSeconds: 3000, actualSeconds: 225 * 60 + 0.2, outcome: .completed
        )
        #expect(session.ending(.at(minute(60))).actualSeconds == 3600)
    }

    @Test func theKindFollowsTheLength() {
        let long = SessionTimeFixture.session(start: start, minutes: 225)
        #expect(long.ending(.at(minute(49))).outcome == .interrupted)
        #expect(long.ending(.at(minute(50))).outcome == .completed)
        let stopped = SessionTimeFixture.session(start: start, minutes: 30, outcome: .interrupted)
        #expect(stopped.ending(.at(minute(50))).outcome == .completed)
        #expect(stopped.ending(.at(minute(40))).outcome == .interrupted)
        let completedEarly = SessionTimeFixture.session(start: start, minutes: 30, outcome: .completed)
        #expect(completedEarly.ending(.at(minute(20))).outcome == .completed)
    }

    @Test func runningTimersKeepTheirPauses() throws {
        let fixture = SessionTimeFixture()
        _ = try fixture.startTask()
        fixture.run(minutes: 10)
        fixture.engine.pauseFocus()
        fixture.run(minutes: 5)
        fixture.engine.resumeFocus()
        fixture.run(minutes: 30)
        fixture.engine.pauseFocus()
        fixture.run(minutes: 5)
        let session = try #require(fixture.engine.stopFocusSession())
        #expect(session.pauses == [FocusPause(startedAt: fixture.minute(10), endedAt: fixture.minute(15))])
        #expect(session.actualSeconds == 40 * 60)
        #expect(session.ending(.at(fixture.minute(20))).actualSeconds == 15 * 60)
    }

    @Test func recordsAndTimersWithoutPausesStillLoad() throws {
        // What the app wrote before this key, for a record and for a running timer that was paused before.
        let session = try JSONDecoder().decode(FocusSession.self, from: Data("""
        {"id":"6F1B1D5C-8A39-4B7B-9F0F-0F3B0E1E9A01","taskID":"6F1B1D5C-8A39-4B7B-9F0F-0F3B0E1E9A02","taskTitle":"Report",
         "startedAt":100,"endedAt":13600,"plannedSeconds":3000,"actualSeconds":13500,"outcome":"completed"}
        """.utf8))
        #expect(session.pauses == nil)
        let fixture = SessionTimeFixture()
        let now = fixture.start.timeIntervalSinceReferenceDate
        let task = TaskItem(title: "Report", createdAt: fixture.start)
        let settings = try #require(String(bytes: try JSONEncoder().encode(fixture.engine.settings), encoding: .utf8))
        let timer = """
        {"active":{"_0":{"sessionID":"6F1B1D5C-8A39-4B7B-9F0F-0F3B0E1E9A03","taskID":"\(task.id)","taskTitle":"Report",
         "startedAt":\(now),"plannedSeconds":3000,"accumulatedActiveSeconds":600,"lastResumedAt":\(now + 1200)},
         "phase":"focusing","settings":\(settings)}}
        """
        var snapshot = FocusStoreSnapshot(tasks: [task], selectedTaskID: task.id)
        snapshot.timer = try JSONDecoder().decode(StoredFocusTimer.self, from: Data(timer.utf8))
        fixture.clock.advance(by: 40 * 60)
        let engine = PomodoroEngine(clock: fixture.clock, store: InMemoryFocusStore(initialSnapshot: snapshot))
        #expect(engine.elapsedFocusSeconds() == 1800)
        engine.pauseFocus()
        fixture.clock.advance(by: 600)
        engine.resumeFocus()
        fixture.clock.advance(by: 600)
        let recorded = try #require(engine.stopFocusSession())
        #expect(recorded.actualSeconds == 2400)
        // 10 minutes of pause are only known as a sum, 10 more have their place.
        #expect(recorded.ending(.at(fixture.minute(45))).actualSeconds == 1800)
    }
}

@MainActor
@Suite("Correcting a recorded session")
struct SessionCorrectionTests {
    private let fixture = SessionTimeFixture()
    private var engine: PomodoroEngine { fixture.engine }

    /// 225 minutes recorded for a plan of 50.
    private func recordLongSession() throws -> FocusSession {
        _ = try fixture.startTask()
        fixture.run(minutes: 225)
        return try #require(engine.stopFocusSession())
    }

    @Test func theEndReachesTheNextSessionOrNow() throws {
        let session = try recordLongSession()
        fixture.run(minutes: 5)
        #expect(engine.sessionEndRange(session.id) == fixture.minute(1)...fixture.minute(230))
        _ = try fixture.startTask("Next")
        fixture.run(minutes: 5)
        #expect(engine.sessionEndRange(session.id) == fixture.minute(1)...fixture.minute(230))
        engine.stopFocusSession()
        fixture.run(minutes: 60)
        #expect(engine.sessionEndRange(session.id) == fixture.minute(1)...fixture.minute(230))
        #expect(engine.sessionEndRange(UUID()) == nil)
    }

    @Test func overlappingRecordsKeepTheirOwnEnd() {
        let first = SessionTimeFixture.session(start: fixture.start, minutes: 60)
        let second = SessionTimeFixture.session(start: fixture.minute(30), minutes: 60)
        let short = SessionTimeFixture.session(start: fixture.minute(200), minutes: 0.5, outcome: .interrupted)
        let engine = PomodoroEngine(
            clock: ManualFocusClock(initialDate: fixture.minute(200.5)),
            store: InMemoryFocusStore(initialSnapshot: FocusStoreSnapshot(sessions: [first, second, short]))
        )
        #expect(engine.sessionEndRange(first.id) == fixture.minute(1)...fixture.minute(60))
        // It ended less than a minute ago, so there is no other end to choose yet.
        #expect(engine.sessionEndRange(short.id) == nil)
    }

    @Test func theRunningSessionCannotBeChanged() throws {
        _ = try fixture.startTask()
        fixture.run(minutes: 5)
        let id = try #require(engine.activeSession?.sessionID)
        #expect(engine.sessionEndRange(id) == nil)
        engine.changeSessionEnd(id, to: .planned)
        engine.deleteSession(id)
        #expect(engine.isFocusActive)
        #expect(engine.pendingSessionChange == nil)
        #expect(engine.pendingDeletion == nil)
    }

    @Test func aChosenEndStaysInsideTheLimits() throws {
        let session = try recordLongSession()
        engine.changeSessionEnd(session.id, to: .at(fixture.minute(-30)))
        #expect(engine.sessions.first?.endedAt == fixture.minute(1))
        engine.changeSessionEnd(session.id, to: .at(fixture.minute(900)))
        #expect(engine.sessions.first?.endedAt == fixture.minute(225))
    }

    @Test func totalsDotsAndEstimatesFollowAndUndoRestoresAll() throws {
        let session = try recordLongSession()
        let task = try #require(engine.tasks.first)
        engine.changeSessionEnd(session.id, to: .at(fixture.minute(30)))
        #expect(engine.actualMinutes(for: task.id) == 30)
        #expect(engine.effortPips(for: task).first?.kind == .partial(actualSeconds: 1800))
        #expect(engine.planningHistory.sessions(for: task.id).map(\.actualSeconds) == [1800])
        #expect(engine.pendingSessionChange?.session.actualSeconds == 1800)
        #expect(try store()?.sessions.map(\.actualSeconds) == [1800])
        fixture.clock.advance(by: 3.4)
        engine.undoSessionChange()
        #expect(engine.sessions == [session])
        #expect(engine.pendingSessionChange == nil)
        #expect(engine.effortPips(for: task).first?.kind == .completed)
    }

    @Test func anEndThatDidNotChangeOffersNoUndo() throws {
        let session = try recordLongSession()
        engine.changeSessionEnd(session.id, to: .at(session.endedAt))
        #expect(engine.pendingSessionChange == nil)
        #expect(engine.sessions == [session])
    }

    @Test func theUndoOfAChangeEndsWithItsTime() throws {
        let session = try recordLongSession()
        engine.changeSessionEnd(session.id, to: .planned)
        fixture.clock.advance(by: 3.5)
        engine.undoSessionChange()
        #expect(engine.sessions.first?.actualSeconds == 3000)
        let id = try #require(engine.pendingSessionChange?.id)
        engine.finishUndo(id: id)
        #expect(engine.pendingSessionChange == nil)
    }

    @Test func aDeletedSessionIsGoneAtOnceButStoredUntilTheUndoTimeIsOver() throws {
        let session = try recordLongSession()
        engine.deleteSession(session.id)
        #expect(engine.sessions.isEmpty)
        #expect(engine.pendingDeletion?.target == .session(session.id))
        #expect(try store()?.sessions == [session])
        engine.undoDeletion()
        #expect(engine.sessions == [session])
        engine.deleteSession(session.id)
        fixture.clock.advance(by: 3.5)
        engine.tick()
        #expect(try store()?.sessions.isEmpty == true)
    }

    @Test func closingTheAppFinishesTheDeletionOfASession() throws {
        let session = try recordLongSession()
        engine.deleteSession(session.id)
        let relaunched = PomodoroEngine(clock: fixture.clock, store: fixture.store)
        #expect(relaunched.sessions.isEmpty)
        #expect(try store()?.sessions.isEmpty == true)
        #expect(relaunched.pendingDeletion == nil)
    }

    @Test func oneUndoAtATime() throws {
        let session = try recordLongSession()
        let other = try #require(engine.addTask(title: "Other"))
        engine.deleteTask(other.id)
        engine.changeSessionEnd(session.id, to: .planned)
        #expect(engine.pendingDeletion == nil)
        #expect(try store()?.tasks.count == 1)
        engine.deleteSession(session.id)
        #expect(engine.pendingSessionChange == nil)
        #expect(engine.pendingDeletion != nil)
        engine.undoDeletion()
        let task = try #require(engine.tasks.first)
        engine.changeSessionEnd(session.id, to: .at(fixture.minute(20)))
        engine.completeTask(task.id)
        #expect(engine.pendingSessionChange == nil)
    }

    @Test func aQueueItemFollowsChangeDeletionAndUndo() throws {
        let queue = try #require(engine.addQueue(name: "Books", cadence: .daily(targetMinutes: 60), firstItemTitle: "DDIA"))
        let item = try #require(engine.queues.first?.items.first)
        engine.startTimer(for: .queueItem(queueID: queue.id, itemID: item.id))
        fixture.run(minutes: 225)
        let session = try #require(engine.stopFocusSession())
        func spent() -> Double? { engine.queues.first?.items.first.map { $0.spentSeconds / 60 } }
        engine.changeSessionEnd(session.id, to: .planned)
        #expect(spent() == 50)
        engine.undoSessionChange()
        #expect(spent() == 225)
        engine.deleteSession(session.id)
        #expect(spent() == 0)
        #expect(try store()?.queues.first?.items.first?.spentSeconds == 225 * 60)
        try engine.reloadStoredEntities()
        #expect(spent() == 0)
        engine.undoDeletion()
        #expect(spent() == 225)
        engine.deleteSession(session.id)
        engine.finishDeletion()
        #expect(try store()?.queues.first?.items.first?.spentSeconds == 0)
    }

    @Test func aCorrectedEndBeforeMidnightMovesTheSessionToItsDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let midnight = calendar.startOfDay(for: fixture.start).addingTimeInterval(86_400)
        fixture.clock.set(midnight.addingTimeInterval(-3600))
        _ = try fixture.startTask()
        fixture.run(minutes: 225)
        let session = try #require(engine.stopFocusSession())
        func day(_ date: Date) -> ScheduleDay {
            ScheduleDay(
                day: date, now: fixture.clock.now(), calendar: calendar, events: [], sessions: engine.sessions, activeSession: nil
            )
        }
        #expect(day(midnight).completedPomodoros == 1)
        engine.changeSessionEnd(session.id, to: .planned)
        #expect(day(midnight).focus.isEmpty)
        let evening = day(midnight.addingTimeInterval(-60))
        #expect(evening.completedPomodoros == 1)
        #expect(evening.spentSeconds == 3000)
        #expect(evening.focus.first?.overrunStart == nil)
    }

    @Test func aRemoteDeletionEndsTheUndoOfAChange() throws {
        let session = try recordLongSession()
        engine.changeSessionEnd(session.id, to: .planned)
        var remote = try #require(try store())
        remote.sessions = []
        try fixture.store.save(remote)
        try engine.reloadStoredEntities()
        #expect(engine.pendingSessionChange == nil)
        engine.changeSessionEnd(session.id, to: .planned)
        #expect(engine.sessions.isEmpty)
    }

    @Test func aChangeFromAnotherDeviceEndsTheUndoButARoundedFileDoesNot() throws {
        let session = try recordLongSession()
        engine.changeSessionEnd(session.id, to: .planned)
        try engine.reloadStoredEntities()
        #expect(engine.pendingSessionChange != nil)
        var remote = try #require(try store())
        remote.sessions = [session.ending(.at(fixture.minute(20)))]
        try fixture.store.save(remote)
        try engine.reloadStoredEntities()
        #expect(engine.pendingSessionChange == nil)
        #expect(engine.sessions.first?.actualSeconds == 1200)
    }

    @Test func aWidgetLeavesAForgottenTimerToTheApp() throws {
        let task = try fixture.startTask()
        let other = try #require(engine.addTask(title: "Other"))
        fixture.run(minutes: 109)
        #expect(!engine.asksBeforeCompletingWidgetTask(task.id, displayedStepID: nil))
        fixture.run(minutes: 1)
        #expect(engine.asksBeforeCompletingWidgetTask(task.id, displayedStepID: nil))
        #expect(!engine.asksBeforeCompletingWidgetTask(task.id, displayedStepID: UUID()))
        #expect(!engine.asksBeforeCompletingWidgetTask(other.id, displayedStepID: nil))
        engine.requestCompletion(of: task.id)
        #expect(engine.isFocusActive)
        #expect(engine.takeRequestedCompletion() == .task(task.id))
        #expect(engine.takeRequestedCompletion() == nil)
    }

    private func store() throws -> FocusStoreSnapshot? { try fixture.store.load() }
}
