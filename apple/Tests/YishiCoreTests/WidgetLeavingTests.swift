import Foundation
import Testing
@testable import YishiCore

/// A task completed in a widget stays checked for a few seconds, then its row leaves.
@MainActor
@Suite("A completed task in a widget")
struct WidgetLeavingTests {
    private let calendar: Calendar
    private let start = Date(timeIntervalSince1970: 1_765_152_000 + 10 * 3_600) // 2025-12-08 10:00 UTC
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_765_152_000 + 10 * 3_600))
    private let store = InMemoryFocusStore()

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        self.calendar = calendar
    }

    private func engine(_ titles: String...) -> PomodoroEngine {
        let engine = PomodoroEngine(clock: clock, store: store, settings: FocusSettings(endBehavior: .keepCounting))
        let ids = titles.compactMap { engine.addTask(title: $0, deadline: start.addingTimeInterval(8 * 3_600))?.id }
        engine.setTodayTaskOrder(ids, calendar: calendar)
        return engine
    }

    private func id(_ title: String, in engine: PomodoroEngine) throws -> UUID {
        try #require(engine.tasks.first { $0.title == title }).id
    }

    /// The snapshot as a widget loads it for an entry of its timeline.
    private func entry(_ engine: PomodoroEngine, _ seconds: Double) throws -> TaskWidgetSnapshot {
        let bytes = try JSONEncoder().encode(engine.taskWidgetSnapshot(calendar: calendar))
        return try JSONDecoder().decode(TaskWidgetSnapshot.self, from: bytes)
            .recalculated(at: start.addingTimeInterval(seconds), calendar: calendar)
    }

    /// The rows of the Today widget. A check mark stands before a completed one.
    private func today(_ engine: PomodoroEngine, _ seconds: Double) throws -> [String] {
        let tasks = try entry(engine, seconds).todayTasks(at: start.addingTimeInterval(seconds), calendar: calendar)
        return tasks.allDone == nil ? tasks.rows.map { ($0.isDone ? "✓" : "") + $0.title } : ["All done"]
    }

    private func complete(_ title: String, in engine: PomodoroEngine, at seconds: Double) throws {
        clock.set(start.addingTimeInterval(seconds))
        engine.completeWidgetTask(try id(title, in: engine), calendar: calendar)
    }

    // MARK: Entries

    @Test func oneSnapshotHoldsTheRowAndItsLeaving() throws {
        let engine = engine("A", "B", "C")
        var writes = 0
        engine.observeTaskWidgetChanges { _ in writes += 1 }
        writes = 0
        try complete("B", in: engine, at: 0)
        #expect(writes == 1)
        #expect(try today(engine, 0) == ["A", "✓B", "C"])
        #expect(try today(engine, 2.99) == ["A", "✓B", "C"])
        #expect(try today(engine, 3) == ["A", "C"])

        let tasks = try entry(engine, 0).todayTasks(at: start, calendar: calendar)
        #expect(tasks.open.map(\.title) == ["A", "C"])
        #expect(tasks.doneCount == 1)
        #expect(tasks.total == 3)
        #expect(try entry(engine, 0).today(at: start, calendar: calendar) == (1, 3))
    }

    @Test func theLastTaskStaysBeforeAllDone() throws {
        let engine = engine("A")
        try complete("A", in: engine, at: 0)
        #expect(try today(engine, 0) == ["✓A"])
        #expect(try today(engine, 2.99) == ["✓A"])
        #expect(try today(engine, 3) == ["All done"])
    }

    @Test func midnightInBetweenDoesNotCutTheTimeShort() throws {
        let midnight = 14.0 * 3_600
        let engine = engine("A", "B")
        try complete("A", in: engine, at: midnight - 1)
        #expect(try today(engine, midnight - 1) == ["✓A", "B"])
        #expect(try today(engine, midnight) == ["✓A", "B"])
        #expect(try today(engine, midnight + 2) == ["B"])
        let schedule = engine.taskWidgetSnapshot(calendar: calendar)
            .todaySchedule(after: clock.now(), calendar: calendar)
        #expect(schedule.dates == [midnight, midnight + 2].map(start.addingTimeInterval))
        #expect(schedule.reload == schedule.dates.last)
    }

    @Test func otherWidgetsKeepTheRowToo() throws {
        let engine = engine("A", "B", "C")
        try complete("A", in: engine, at: 0)
        for seconds in [0, 2.99, 3] {
            let snapshot = try entry(engine, seconds)
            let date = start.addingTimeInterval(seconds)
            let expected = seconds < 3 ? ["A", "B", "C"] : ["B", "C"]
            #expect(snapshot.nextTasks(at: date, calendar: calendar, includingDone: true).map(\.title) == expected)
            #expect(snapshot.nextTasks(at: date, calendar: calendar).map(\.title) == ["B", "C"])
            let quadrants = snapshot.quadrantBuckets(at: date, calendar: calendar, limit: 4).values
            #expect(quadrants.flatMap(\.visible).map(\.title) == expected)
            #expect(quadrants.map(\.total).reduce(0, +) == expected.count)
        }
        #expect(engine.taskWidgetSnapshot(calendar: calendar).refreshDates(after: start, calendar: calendar).first
            == start.addingTimeInterval(3))
    }

    @Test func theCountsBelowTheQuadrantsChangeAtOnce() throws {
        let engine = engine("A", "B")
        func counts(_ seconds: Double) throws -> [Int] {
            let snapshot = try entry(engine, seconds)
            let tile = snapshot.quadrantBuckets(
                at: start.addingTimeInterval(seconds), calendar: calendar, limit: 1
            ).values.reduce(0) { $0 + $1.total }
            return [snapshot.taskCount(isUrgent: true) + snapshot.taskCount(isUrgent: false), tile]
        }
        #expect(try counts(0) == [2, 2])
        try complete("A", in: engine, at: 0)
        // The tile still counts the checked row, so "1 more" stays and the row does not shift.
        #expect(try counts(0) == [1, 2])
        #expect(try counts(3) == [1, 1])
    }

    @Test func theTimelineIsShortWhileARowIsLeaving() throws {
        let engine = engine("A", "B")
        let whole = engine.taskWidgetSnapshot(calendar: calendar).todaySchedule(after: start, calendar: calendar)
        #expect(whole.dates.count == 56)
        #expect(whole.reload == whole.dates.last)

        try complete("A", in: engine, at: 0)
        let short = engine.taskWidgetSnapshot(calendar: calendar).todaySchedule(after: start, calendar: calendar)
        // The row leaves, four quarters of an hour, 12:00, 17:00, the deadline at 18:00, 21:00 and midnight.
        #expect(short.dates == [3, 900, 1_800, 2_700, 3_600, 7_200, 25_200, 28_800, 39_600, 50_400].map(start.addingTimeInterval))
        #expect(short.reload == start.addingTimeInterval(3_600))
        // The first load after that goes back to the whole day.
        let later = start.addingTimeInterval(3_600)
        #expect(engine.taskWidgetSnapshot(calendar: calendar).todaySchedule(after: later, calendar: calendar).reload
            == start.addingTimeInterval(14 * 3_600))
    }

    // MARK: Place

    @Test func aTimerThatEndsWithTheTaskLeavesEveryRowInPlace() throws {
        let engine = PomodoroEngine(clock: clock, store: store, settings: FocusSettings(endBehavior: .keepCounting))
        for (index, title) in ["A", "B", "C"].enumerated() {
            engine.addTask(title: title, deadline: start.addingTimeInterval(Double(6 + index) * 3_600))
        }
        engine.startWidgetTask(try id("C", in: engine))
        clock.set(start.addingTimeInterval(600))
        engine.stopFocusSession()
        engine.startWidgetTask(try id("B", in: engine))
        let before = try today(engine, 1_200)
        #expect(before.first == "C")
        try complete("B", in: engine, at: 1_200)
        #expect(try today(engine, 1_200) == before.map { $0 == "B" ? "✓B" : $0 })
        #expect(engine.activeSession == nil)

        // The app's undo keeps the recorded time and does not start the timer again.
        engine.undoWidgetCompletion(try id("B", in: engine))
        #expect(engine.activeSession == nil)
        #expect(engine.sessions.count == 2)
        #expect(engine.incompleteTasks.count == 3)
    }

    /// A task without a date stands first in Today after its timer has stopped.
    @Test(arguments: ["A", "U"], [false, true])
    func theTaskToResumeKeepsItsPlace(completed: String, isTiming: Bool) throws {
        let engine = PomodoroEngine(clock: clock, store: store, settings: FocusSettings(endBehavior: .keepCounting))
        for (index, title) in ["A", "B"].enumerated() {
            engine.addTask(title: title, deadline: start.addingTimeInterval(Double(6 + index) * 3_600))
        }
        engine.addTask(title: "U")
        engine.startWidgetTask(try id("U", in: engine))
        clock.set(start.addingTimeInterval(600))
        engine.stopFocusSession()
        if isTiming { engine.startWidgetTask(try id(completed, in: engine)) }
        func next(_ seconds: Double) throws -> [String] {
            try entry(engine, seconds)
                .nextTasks(at: start.addingTimeInterval(seconds), calendar: calendar, includingDone: true).map(\.title)
        }
        #expect(try today(engine, 1_200) == ["U", "A", "B"])
        #expect(try next(1_200) == ["U", "A", "B"])

        try complete(completed, in: engine, at: 1_200)
        let checked = ["U", "A", "B"].map { $0 == completed ? "✓\($0)" : $0 }
        for seconds in [1_200, 1_202.9] {
            #expect(try today(engine, seconds) == checked)
            #expect(try next(seconds) == ["U", "A", "B"])
        }
        // A second row joins with everything still in its place.
        try complete("B", in: engine, at: 1_201)
        #expect(try today(engine, 1_203.9) == checked.map { $0 == "B" ? "✓B" : $0 })
    }

    /// The task worked on before the last one takes the first place, but only when the checked row has left.
    @Test func theTaskWorkedOnBeforeMovesUpOnceTheLastOneHasLeft() throws {
        let engine = PomodoroEngine(clock: clock, store: store, settings: FocusSettings(endBehavior: .keepCounting))
        for (index, title) in ["A", "B", "C"].enumerated() {
            engine.addTask(title: title, deadline: start.addingTimeInterval(Double(5 + index) * 3_600))
        }
        for (index, title) in ["B", "C"].enumerated() {
            engine.startWidgetTask(try id(title, in: engine))
            clock.set(start.addingTimeInterval(Double(index + 1) * 600))
            engine.stopFocusSession()
        }
        #expect(try today(engine, 1_200) == ["C", "A", "B"])
        try complete("C", in: engine, at: 1_200)
        for seconds in [1_200, 1_202.9] { #expect(try today(engine, seconds) == ["✓C", "A", "B"]) }
        for seconds in [1_203.0, 1_300] { #expect(try today(engine, seconds) == ["B", "A"]) }
        let snapshot = try entry(engine, 1_203), left = start.addingTimeInterval(1_203)
        #expect(snapshot.todayMoves(at: left, limit: 3, calendar: calendar) == [try id("B", in: engine): left])

        // The second tap takes the completion back, and everything stays where it was.
        engine.undoWidgetCompletion(try id("C", in: engine))
        for seconds in [1_202.0, 1_203, 1_300] { #expect(try today(engine, seconds) == ["C", "A", "B"]) }
    }

    @Test func theTaskToResumeDidNotMoveWhenTheRowBelowItLeft() throws {
        let engine = PomodoroEngine(clock: clock, store: store, settings: FocusSettings(endBehavior: .keepCounting))
        for (index, title) in ["A", "B"].enumerated() {
            engine.addTask(title: title, deadline: start.addingTimeInterval(Double(6 + index) * 3_600))
        }
        engine.addTask(title: "U")
        engine.startWidgetTask(try id("U", in: engine))
        clock.set(start.addingTimeInterval(600))
        engine.stopFocusSession()
        try complete("A", in: engine, at: 1_200)
        let snapshot = try entry(engine, 1_203), left = start.addingTimeInterval(1_203)
        let moved = [try id("B", in: engine): left]
        #expect(snapshot.todayMoves(at: left, limit: 3, calendar: calendar) == moved)
        #expect(snapshot.nextMoves(at: left, calendar: calendar) == moved)
    }

    @Test func theCheckMarkHidesTheNextDateOfARepeatingTask() throws {
        let engine = engine("B")
        engine.addTask(
            title: "A", deadline: start.addingTimeInterval(9 * 3_600), repeatRule: TaskRepeatRule(.daily), calendar: calendar
        )
        let before = engine.tasks
        let repeating = try id("A", in: engine)
        try complete("A", in: engine, at: 0)
        #expect(engine.tasks.count == 3)
        func next(_ seconds: Double) throws -> [Bool] {
            let date = start.addingTimeInterval(seconds)
            return try entry(engine, seconds).nextTasks(at: date, calendar: calendar, includingDone: true)
                .filter { $0.title == "A" }.map(\.isDone)
        }
        #expect(try next(1) == [true])
        #expect(try next(3) == [false])
        engine.undoWidgetCompletion(repeating)
        #expect(engine.tasks == before)
    }

    // MARK: Undo

    @Test func aSecondTapBringsBackTheTaskAsItWas() throws {
        let engine = engine("A", "B", "C")
        let before = engine.tasks
        let shown = engine.taskWidgetSnapshot(calendar: calendar)
        let first = try id("A", in: engine)
        try complete("A", in: engine, at: 0)
        #expect(engine.pendingUndoCompletion == nil)
        engine.undoWidgetCompletion(first)
        #expect(engine.tasks == before)
        #expect(engine.taskWidgetSnapshot(calendar: calendar) == shown)
        // A tap on the picture of a moment ago changes nothing more.
        engine.undoWidgetCompletion(first)
        #expect(engine.tasks == before)
    }

    @Test func severalTasksLeaveTogetherAfterTheLastTap() throws {
        let engine = engine("A", "B", "C", "D")
        try complete("B", in: engine, at: 0)
        try complete("D", in: engine, at: 2)
        try complete("A", in: engine, at: 4.5)
        for seconds in [4.5, 7.4] { #expect(try today(engine, seconds) == ["✓A", "✓B", "C", "✓D"]) }
        #expect(try today(engine, 7.5) == ["C"])
        #expect(engine.taskWidgetSnapshot(calendar: calendar).todaySchedule(after: clock.now(), calendar: calendar).dates.first
            == start.addingTimeInterval(7.5))
    }

    @Test func aTapAfterTheRowsHaveLeftDoesNotBringThemBack() throws {
        let engine = engine("A", "B", "C")
        try complete("A", in: engine, at: 0)
        try complete("C", in: engine, at: 3.2)
        #expect(try today(engine, 3.2) == ["B", "✓C"])
        #expect(try today(engine, 6.2) == ["B"])
    }

    @Test(arguments: ["A", "B"])
    func anUndoOfOneTaskDoesNotChangeTheTimeOfTheOther(title: String) throws {
        let engine = engine("A", "B", "C")
        try complete("A", in: engine, at: 0)
        try complete("B", in: engine, at: 1)
        clock.set(start.addingTimeInterval(1.5))
        engine.undoWidgetCompletion(try id(title, in: engine))
        let rows = ["A", "B", "C"].map { $0 == title || $0 == "C" ? $0 : "✓" + $0 }
        #expect(try today(engine, 1.5) == rows)
        #expect(try today(engine, 3.99) == rows)
        #expect(try today(engine, 4) == [title, "C"])
    }

    @Test func aRowThatIsStillShownLateCanComeBack() throws {
        let engine = engine("A", "B")
        try complete("A", in: engine, at: 0)
        clock.set(start.addingTimeInterval(4.5))
        engine.undoWidgetCompletion(try id("A", in: engine))
        #expect(engine.incompleteTasks.count == 2)
    }

    @Test func theUndoOfTheAppStaysWithTheApp() throws {
        let engine = engine("A", "B", "C")
        try complete("A", in: engine, at: 0)
        engine.completeTask(try id("B", in: engine))
        let notice = try #require(engine.pendingUndoCompletion)
        engine.undoWidgetCompletion(try id("A", in: engine))
        #expect(engine.pendingUndoCompletion == notice)
        #expect(engine.undoTaskCompletion()?.title == "B")
    }

    @Test func aSecondCompletionTapDoesNothing() throws {
        let engine = engine("A", "B")
        try complete("A", in: engine, at: 0)
        try complete("A", in: engine, at: 0.2)
        #expect(engine.incompleteTasks.map(\.title) == ["B"])
        #expect(try today(engine, 3) == ["B"])
    }

    // MARK: Late taps

    @Test func onlyRowsThatChangedTheirPlaceIgnoreATapForAMoment() throws {
        let engine = engine("A", "B", "C", "D")
        try complete("B", in: engine, at: 0)
        let left = start.addingTimeInterval(3)
        func moved(_ seconds: Double, limit: Int = 4) throws -> Set<String> {
            let snapshot = try entry(engine, seconds)
            let moves = snapshot.todayMoves(at: start.addingTimeInterval(seconds), limit: limit, calendar: calendar)
            #expect(moves.values.allSatisfy { $0 == left })
            return Set(try moves.keys.map { id in try #require(engine.tasks.first { $0.id == id }).title })
        }
        #expect(try moved(2.9).isEmpty)
        #expect(try moved(3) == ["C", "D"])
        // A new last row stands where another one stood. The first row never moves.
        #expect(try moved(3, limit: 3) == ["C", "D"])
    }

    @Test func otherWidgetsNoticeMovedRowsToo() throws {
        let engine = PomodoroEngine(clock: clock, store: store)
        for (title, importance) in [("Q1 a", 0.9), ("Q1 b", 0.9), ("Q3", 0.1)] {
            engine.addTask(title: title, importanceScore: importance, deadline: start.addingTimeInterval(1_800))
        }
        let shown = try entry(engine, 0).nextTasks(at: start, calendar: calendar)
        let first = try #require(shown.first)
        try complete(first.title, in: engine, at: 0)
        let left = start.addingTimeInterval(3)
        let snapshot = try entry(engine, 3)
        #expect(snapshot.nextMoves(at: left, calendar: calendar) == [shown[1].id: left, shown[2].id: left])
        // The task in the other quadrant stands where it was.
        let sameQuadrant = shown.dropFirst().filter { $0.quadrant == first.quadrant }.map(\.id)
        #expect(sameQuadrant.count == 1)
        #expect(Array(snapshot.quadrantMoves(at: left, limit: 4, calendar: calendar).keys) == sameQuadrant)
        #expect(snapshot.nextMoves(at: left.addingTimeInterval(2), calendar: calendar).isEmpty)
    }

    @Test func aTapOnAMovedRowCountsOnceTheMomentIsOver() throws {
        let engine = engine("A", "B")
        try complete("A", in: engine, at: 0)
        let second = try id("B", in: engine)
        let left = start.addingTimeInterval(3)
        clock.set(left.addingTimeInterval(TaskWidgetLeaving.lateTapInterval - 0.1))
        #expect(engine.ignoresWidgetTap(onRowMovedAt: left))
        engine.completeWidgetTask(second, movedAt: left)
        #expect(engine.incompleteTasks.count == 1)
        clock.set(left.addingTimeInterval(TaskWidgetLeaving.lateTapInterval))
        engine.completeWidgetTask(second, movedAt: left)
        #expect(engine.incompleteTasks.isEmpty)
    }

    // MARK: Changes from elsewhere

    @Test func aTaskCompletedInTheAppLeavesAtOnce() throws {
        let engine = engine("A", "B")
        engine.completeTask(try id("A", in: engine))
        #expect(try today(engine, 0) == ["B"])
    }

    @Test func aChangeFromAnotherDeviceKeepsTheTime() throws {
        let engine = engine("A", "B", "C")
        try complete("A", in: engine, at: 0)
        clock.set(start.addingTimeInterval(1))
        var remote = try #require(try store.load())
        let second = try #require(remote.tasks.firstIndex { $0.title == "B" })
        remote.tasks[second].isCompleted = true
        remote.tasks[second].completedAt = clock.now()
        try store.save(remote)
        try engine.reloadStoredEntities()
        #expect(try today(engine, 1) == ["✓A", "C"])
        #expect(try today(engine, 3) == ["C"])

        // Another device takes the completion back.
        let first = try #require(remote.tasks.firstIndex { $0.title == "A" })
        remote.tasks[first].isCompleted = false
        remote.tasks[first].completedAt = nil
        try store.save(remote)
        try engine.reloadStoredEntities()
        #expect(try today(engine, 1) == ["A", "C"])
        #expect(try today(engine, 3) == ["A", "C"])
    }

    @Test func aFileOfAnEarlierVersionStillLoads() throws {
        let engine = engine("A", "B")
        let bytes = try JSONEncoder().encode(engine.taskWidgetSnapshot(calendar: calendar))
        #expect(try #require(String(bytes: bytes, encoding: .utf8)).contains("\"tasks\""))
        #expect(try #require(String(bytes: bytes, encoding: .utf8)).contains("leaving") == false)
        try complete("A", in: engine, at: 0)
        // An earlier version reads `tasks` alone, which holds no completed task.
        #expect(engine.taskWidgetSnapshot(calendar: calendar).tasks.map(\.title) == ["B"])
    }

    @Test func aRowThatLeftLeavesTheFileWithoutAReload() throws {
        let engine = engine("A", "B")
        try complete("A", in: engine, at: 0)
        let stored = engine.taskWidgetSnapshot(calendar: calendar)
        clock.set(start.addingTimeInterval(60))
        let current = engine.taskWidgetSnapshot(calendar: calendar)
        #expect(current.leaving == nil)
        #expect(!current.needsReload(after: stored, at: clock.now(), calendar: calendar))
    }
}
