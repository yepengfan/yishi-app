import Foundation
import Testing
@testable import YishiCore

@MainActor
struct DailyTaskOrderTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func reordersOnlyTodayAndPersistsWithNewTasksAtTheEnd() throws {
        let clock = ManualFocusClock(initialDate: start)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let first = try add("First", to: engine, due: start, importance: 0.9, minutes: 50)
        let second = try add("Second", to: engine, due: start, importance: 0.6, minutes: 30)
        let overdue = try add("Overdue", to: engine, due: start.addingTimeInterval(-86_400))
        let undated = try add("Undated", to: engine, due: nil)
        let future = try add("Future", to: engine, due: start.addingTimeInterval(86_400))
        let automatic = engine.rankedPlan().map(\.id)
        #expect(!engine.setTodayTaskOrder([undated.id, first.id, second.id], calendar: calendar))
        #expect(!engine.setTodayTaskOrder([overdue.id, first.id, first.id], calendar: calendar))
        let automaticToday = groups(for: engine).today.map(\.id)
        #expect(!engine.setTodayTaskOrder(automaticToday, calendar: calendar))
        #expect(engine.setTodayTaskOrder([second.id, first.id, overdue.id], calendar: calendar))
        #expect(engine.rankedPlan().map(\.id) == automatic)

        let newHigh = try add("New high", to: engine, due: start, importance: 1)
        let newLow = try add("New overdue", to: engine, due: start.addingTimeInterval(-86_400), importance: 0.4)
        let reloaded = PomodoroEngine(clock: clock, store: store)
        let groups = groups(for: reloaded)
        #expect(groups.hasManualTodayOrder)
        #expect(groups.today.map(\.id) == [second.id, first.id, overdue.id, newHigh.id, newLow.id])
        #expect(groups.undated.map(\.id) == [undated.id])
        #expect(groups.main.map(\.id).contains(undated.id))
        #expect(groups.later.map(\.id) == [future.id])
    }

    @Test func completedAndDeletedTasksDropOutAndRestoreClearsTodaysPositions() throws {
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: start), store: InMemoryFocusStore())
        let soon = start.addingTimeInterval(3_600)
        let first = try add("First", to: engine, due: soon, minutes: 60)
        let second = try add("Second", to: engine, due: soon, minutes: 45)
        let third = try add("Third", to: engine, due: soon, minutes: 30)
        #expect(engine.setTodayTaskOrder([third.id, second.id, first.id], calendar: calendar))
        _ = engine.completeTask(third.id)
        engine.deleteTask(second.id)
        let new = try add("New", to: engine, due: soon, importance: 0.5)
        #expect(groups(for: engine).today.map(\.id) == [first.id, new.id])
        engine.restoreAutomaticTodayTaskOrder(calendar: calendar)
        #expect(!groups(for: engine).hasManualTodayOrder)
        #expect(engine.tasks.allSatisfy { $0.dailyOrderPosition == nil })
    }

    @Test func localMidnightDiscardsTheOverrideWithoutRemovingTheTasks() throws {
        let clock = ManualFocusClock(initialDate: try Date("2026-12-17T07:59:00Z", strategy: .iso8601))
        let west = try #require(TimeZone(identifier: "America/Los_Angeles"))
        var local = calendar
        local.timeZone = west
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let first = try add("First", to: engine, due: clock.now())
        let second = try #require(engine.addTask(
            title: "Second",
            importanceScore: 0.4,
            deadline: TaskItem.encodedAllDayDeadline(for: clock.now(), calendar: local),
            isDueAllDay: true,
            calendar: local
        ))
        let tomorrow = try add("Tomorrow", to: engine, due: clock.now().addingTimeInterval(60))
        #expect(engine.setTodayTaskOrder([second.id, first.id], calendar: local))
        #expect(groups(for: engine, timeZone: west).today.map(\.id) == [second.id, first.id])
        engine.updateTask(
            first.id, title: first.title, importanceScore: first.importanceScore,
            deadline: clock.now().addingTimeInterval(3_600), userOverrideMinutes: 25, calendar: local
        )
        clock.advance(by: 60)
        let groups = groups(for: engine, timeZone: west)
        #expect(!groups.hasManualTodayOrder)
        let automatic = engine.rankedPlan().map(\.id)
        #expect(groups.today.map(\.id) == automatic)
        #expect(Set(groups.main.map(\.id)) == Set([first.id, second.id, tomorrow.id]))
    }

    @Test func movesTodayTasksIntoTheReleasedSlot() throws {
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: start), store: InMemoryFocusStore())
        for (title, minutes) in [("First", 90), ("Second", 60), ("Third", 30)] {
            _ = try add(title, to: engine, due: start, minutes: minutes)
        }
        let undated = try add("Undated", to: engine, due: nil)
        let automatic = groups(for: engine).today.map(\.id)
        try #require(automatic.count == 3)
        let (top, middle, bottom) = (automatic[0], automatic[1], automatic[2])

        #expect(!engine.moveTodayTasks([middle], before: bottom, calendar: calendar))
        #expect(!engine.moveTodayTasks([undated.id], before: top, calendar: calendar))
        #expect(!groups(for: engine).hasManualTodayOrder)

        #expect(engine.moveTodayTasks([bottom], before: top, calendar: calendar))
        #expect(groups(for: engine).today.map(\.id) == [bottom, top, middle])
        #expect(engine.moveTodayTasks([bottom], before: nil, calendar: calendar))
        #expect(groups(for: engine).today.map(\.id) == [top, middle, bottom])
        #expect(groups(for: engine).hasManualTodayOrder)
        #expect(engine.moveTodayTasks([top, undated.id], before: bottom, calendar: calendar))
        #expect(groups(for: engine).today.map(\.id) == [middle, top, bottom])
        #expect(engine.moveTodayTasks([middle], before: middle, calendar: calendar) == false)
        #expect(groups(for: engine).undated.map(\.id) == [undated.id])
    }

    @Test func movingBeforeAnUndatedResumeTaskKeepsItsVisibleSlot() throws {
        let clock = ManualFocusClock(initialDate: start)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        _ = try add("Urgent", to: engine, due: start.addingTimeInterval(3_600), minutes: 120)
        _ = try add("Second", to: engine, due: start.addingTimeInterval(10 * 3_600), minutes: 30)
        _ = try add("Third", to: engine, due: start.addingTimeInterval(11 * 3_600), minutes: 20)
        let resumed = try add("Resumed", to: engine, due: nil)
        engine.launchFocus(on: resumed.id)
        clock.advance(by: 5 * 60)
        engine.stopFocusSession()
        let visible = engine.planningTaskGroups(for: engine.rankedPlan(), at: clock.now(), calendar: calendar)
            .today.map(\.id)
        try #require(visible.count == 4 && visible[0] == resumed.id)

        #expect(engine.moveTodayTasks([visible[3]], before: resumed.id, calendar: calendar))
        #expect(groups(for: engine).today.map(\.id) == [visible[3], visible[1], visible[2]])
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func groups(for engine: PomodoroEngine, timeZone: TimeZone = .gmt) -> PlanningTaskGroups {
        PlanningTaskGroups(
            tasks: engine.rankedPlan().map(\.task), now: engine.currentDate, calendar: calendar, timeZone: timeZone
        )
    }

    private func add(
        _ title: String, to engine: PomodoroEngine, due: Date?, importance: Double = 0.7, minutes: Int = 50
    ) throws -> TaskItem {
        try #require(engine.addTask(title: title, importanceScore: importance, deadline: due, userOverrideMinutes: minutes))
    }
}
