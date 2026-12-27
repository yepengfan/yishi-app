import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("Focus dots follow the order the blocks happened")
struct EffortOrderTests {
    private let baseDate = Date(timeIntervalSince1970: 1_765_171_200)

    private struct Fixture {
        let engine: PomodoroEngine
        let clock: ManualFocusClock
        let store: InMemoryFocusStore
    }

    private func makeEngine(
        sessions: [FocusSession] = [], task: TaskItem? = nil, endBehavior: FocusEndBehavior = .keepCounting
    ) throws -> Fixture {
        let clock = ManualFocusClock(initialDate: baseDate)
        let store = InMemoryFocusStore()
        try store.save(FocusStoreSnapshot(tasks: task.map { [$0] } ?? [], sessions: sessions))
        let engine = PomodoroEngine(clock: clock, store: store, settings: FocusSettings(endBehavior: endBehavior))
        return Fixture(engine: engine, clock: clock, store: store)
    }

    private func session(
        _ outcome: SessionOutcome, minutes: Double = 25, endingAt offset: TimeInterval, on taskID: UUID, id: UUID = UUID()
    ) -> FocusSession {
        let end = baseDate.addingTimeInterval(offset)
        return FocusSession(
            id: id, taskID: taskID, taskTitle: "Report", startedAt: end.addingTimeInterval(-minutes * 60), endedAt: end,
            plannedSeconds: 1_500, actualSeconds: minutes * 60, outcome: outcome
        )
    }

    /// Five completed, one stopped early, one completed, all before `baseDate`.
    private func ownerHistory(on taskID: UUID) -> [FocusSession] {
        let outcomes: [SessionOutcome] = Array(repeating: .completed, count: 5) + [.interrupted, .completed]
        return outcomes.enumerated().map { index, outcome in
            session(outcome, minutes: outcome == .completed ? 25 : 10, endingAt: Double(index - 7) * 3_600, on: taskID)
        }
    }

    private let partial = EffortPip.Kind.partial(actualSeconds: 600)

    @Test func stoppedBlockStaysBeforeALaterCompletedOne() throws {
        let task = TaskItem(title: "Report", userOverrideMinutes: 225)
        let fixture = try makeEngine(sessions: ownerHistory(on: task.id), task: task)
        let engine = fixture.engine
        engine.launchFocus(on: task.id)

        let expected = Array(repeating: EffortPip.Kind.completed, count: 5) + [partial, .completed, .active, .remaining]
        #expect(engine.effortPips(for: task).map(\.kind) == expected)
        #expect(engine.effortPips(for: task).map(\.id) == Array(0..<9))

        let widget = try #require(engine.taskWidgetSnapshot().tasks.first { $0.id == task.id })
        #expect(widget.effort == expected)
        let activity = try #require(engine.liveActivitySnapshot())
        #expect(activity.effortPips.map(\.kind) == Array(expected.prefix(6)))
        #expect(activity.hasMoreEffortDots)
        let day = ScheduleDay(
            day: baseDate, now: baseDate.addingTimeInterval(60), calendar: utc, events: [],
            sessions: engine.sessions.filter { $0.startedAt >= utc.startOfDay(for: baseDate) },
            activeSession: engine.activeSession
        )
        #expect(day.tasks.first?.pips.map(\.kind) == Array(expected.dropFirst(3).dropLast()))
    }

    /// The limit is unchanged, so time order decides which dots come before the ellipsis.
    @Test func overTheLimitTheEarliestDotsAreVisible() throws {
        let task = TaskItem(title: "Report", userOverrideMinutes: 25)
        var history = (0..<8).map { session(.completed, endingAt: Double($0 - 10) * 3_600, on: task.id) }
        history.append(session(.interrupted, minutes: 10, endingAt: -8.5 * 3_600, on: task.id))
        let engine = try makeEngine(sessions: history, task: task).engine
        engine.launchFocus(on: task.id)

        let kinds = engine.effortPips(for: task).map(\.kind)
        #expect(kinds.count == 10)
        #expect(Array(kinds.prefix(8)) == [.completed, .completed, partial] + Array(repeating: .completed, count: 5))
        #expect(kinds.last == .active)

        let activity = try #require(engine.liveActivitySnapshot())
        #expect(activity.effortPips.map(\.kind) == [.completed, .completed, partial, .completed, .completed, .completed])
        #expect(activity.hasMoreEffortDots)
        #expect(activity.completedPomodoros == 8)
        #expect(activity.partialEffort?.totalSeconds == 600)
    }

    @Test func equalTimesKeepOneOrderWhateverTheStoredOrder() throws {
        let task = TaskItem(title: "Report", userOverrideMinutes: 25)
        let low = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let high = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let longer = session(.completed, minutes: 30, endingAt: -60, on: task.id, id: high)
        let sameSpan = [
            session(.interrupted, minutes: 10, endingAt: -60, on: task.id, id: low),
            session(.completed, minutes: 10, endingAt: -60, on: task.id, id: high)
        ]
        for history in [sameSpan, sameSpan.reversed()] {
            let engine = try makeEngine(sessions: Array(history), task: task).engine
            #expect(engine.effortPips(for: task).map(\.kind) == [partial, .completed])
        }
        for history in [[longer, sameSpan[0]], [sameSpan[0], longer]] {
            let engine = try makeEngine(sessions: history, task: task).engine
            #expect(engine.effortPips(for: task).map(\.kind) == [.completed, partial])
        }
    }

    @Test func aBlockFromAnotherDeviceTakesItsPlaceInTimeAndLeavesItWhenDeleted() throws {
        let task = TaskItem(title: "Report", userOverrideMinutes: 25)
        let local = [
            session(.completed, endingAt: -7_200, on: task.id), session(.completed, endingAt: -600, on: task.id)
        ]
        let fixture = try makeEngine(sessions: local, task: task)
        let engine = fixture.engine, store = fixture.store
        engine.launchFocus(on: task.id)
        #expect(engine.effortPips(for: task).map(\.kind) == [.completed, .completed, .active])

        var snapshot = try #require(try store.load())
        snapshot.sessions.append(session(.interrupted, minutes: 10, endingAt: -3_600, on: task.id))
        try store.save(snapshot)
        try engine.reloadStoredEntities()
        #expect(engine.effortPips(for: task).map(\.kind) == [.completed, partial, .completed, .active])
        #expect(engine.liveActivitySnapshot()?.effortPips.map(\.kind) == [.completed, partial, .completed, .active])

        snapshot.sessions.removeLast()
        try store.save(snapshot)
        try engine.reloadStoredEntities()
        #expect(engine.effortPips(for: task).map(\.kind) == [.completed, .completed, .active])
        #expect(engine.liveActivitySnapshot()?.effortPips.map(\.kind) == [.completed, .completed, .active])
    }

    /// A block that overlaps the running one on another device ends first, so the running dot never moves left.
    @Test func theRunningDotKeepsItsPlaceWhenItsBlockEnds() throws {
        let task = TaskItem(title: "Report", userOverrideMinutes: 75)
        let fixture = try makeEngine(task: task)
        let engine = fixture.engine, clock = fixture.clock, store = fixture.store
        engine.launchFocus(on: task.id)
        clock.advance(by: 1_200)
        var snapshot = try #require(try store.load())
        snapshot.sessions.append(session(.interrupted, minutes: 10, endingAt: 900, on: task.id))
        try store.save(snapshot)
        try engine.reloadStoredEntities()
        #expect(engine.effortPips(for: task).map(\.kind) == [partial, .active, .remaining])

        clock.advance(by: 300)
        engine.finishSession(outcome: .completed)
        #expect(engine.effortPips(for: task).map(\.kind) == [partial, .completed, .remaining])
    }

    @Test func anAutomaticBlockThatEndedWithoutTheAppIsPlacedByItsDeadline() throws {
        let task = TaskItem(title: "Report", userOverrideMinutes: 100)
        let fixture = try makeEngine(
            sessions: [session(.interrupted, minutes: 10, endingAt: -60, on: task.id)],
            task: task, endBehavior: .automaticBreak
        )
        let engine = fixture.engine, clock = fixture.clock, store = fixture.store
        engine.launchFocus(on: task.id)
        let published = try #require(engine.liveActivitySnapshot())
        let widget = engine.taskWidgetSnapshot()
        clock.advance(by: 1_560)
        let whileAway: [EffortPip.Kind] = [partial, .completed, .remaining, .remaining]
        #expect(engine.effortPips(for: task).map(\.kind) == whileAway)
        #expect(published.rendered(isStale: true, at: clock.now()).effortPips.map(\.kind) == whileAway)
        #expect(widget.tasks.first?.effort == [partial, .active, .remaining, .remaining])

        var snapshot = try #require(try store.load())
        snapshot.sessions.append(session(.interrupted, minutes: 1, endingAt: 1_550, on: task.id))
        try store.save(snapshot)
        try engine.reloadStoredEntities()
        let expected: [EffortPip.Kind] = [partial, .completed, .partial(actualSeconds: 60), .remaining]
        #expect(engine.effortPips(for: task).map(\.kind) == expected)
        engine.tick()
        #expect(engine.sessions.count == 3)
        #expect(engine.effortPips(for: task).map(\.kind) == expected)
        #expect(engine.liveActivitySnapshot()?.effortPips.map(\.kind) == expected)
    }

    @Test func eachRepeatOrdersItsOwnBlocksAndUndoRestoresThem() throws {
        let fixture = try makeEngine()
        let engine = fixture.engine, clock = fixture.clock
        let task = try #require(engine.addTask(
            title: "Daily practice", deadline: baseDate, userOverrideMinutes: 25, repeatRule: TaskRepeatRule(.daily)
        ))
        func run(_ minutes: Double, on id: UUID) {
            engine.launchFocus(on: id)
            clock.advance(by: minutes * 60)
            engine.stopFocusSession()
        }
        run(10, on: task.id)
        run(25, on: task.id)
        engine.completeTask(task.id)
        #expect(engine.effortPips(for: task).map(\.kind) == [partial, .completed])

        engine.undoTaskCompletion()
        #expect(engine.effortPips(for: task).map(\.kind) == [partial, .completed])

        engine.completeTask(task.id)
        let successor = try #require(engine.incompleteTasks.first)
        run(25, on: successor.id)
        run(10, on: successor.id)
        #expect(engine.effortPips(for: successor).map(\.kind) == [.completed, partial])
        #expect(engine.effortPips(for: task).map(\.kind) == [partial, .completed])
    }

    @Test func theScheduleDayPutsTheRunningBlockLast() throws {
        let taskID = UUID()
        let active = ActiveSessionContext(
            taskID: taskID, taskTitle: "Report", startedAt: baseDate, plannedSeconds: 1_500, lastResumedAt: baseDate
        )
        let day = ScheduleDay(
            day: baseDate, now: baseDate.addingTimeInterval(1_200), calendar: utc, events: [],
            sessions: [
                session(.completed, minutes: 5, endingAt: 900, on: taskID),
                session(.interrupted, minutes: 10, endingAt: -60, on: taskID)
            ],
            activeSession: active
        )
        #expect(day.tasks.first?.pips.map(\.kind) == [partial, .completed, .active])
    }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }
}
