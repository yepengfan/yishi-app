import Foundation
import Testing
@testable import YishiCore

/// How much focus a visit needs before its task comes first.
@MainActor
struct ResumeVisitTests {
    private let clock: ManualFocusClock
    private let engine: PomodoroEngine
    private let calendar: Calendar

    init() {
        clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_767_603_600))
        engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        self.calendar = calendar
    }

    @Test(arguments: [([2.0], false), ([59], false), ([60], true), ([30, 29], false), ([30, 30], true)])
    func aVisitPutsATaskFirstAfterOneMinuteOfFocus(blocks: [TimeInterval], isFirst: Bool) throws {
        let tasks = try undatedPair()
        for seconds in blocks { work(on: tasks[1], for: seconds) }
        try expectFirst(tasks[isFirst ? 1 : 0])
    }

    @Test func aShortBlockOfAnotherTaskChangesNothing() throws {
        let tasks = try undatedPair()
        let other = try #require(engine.addTask(title: "Other", importanceScore: 0.1))
        work(on: tasks[1], for: 25 * 60)
        work(on: other, for: 2)
        try expectFirst(tasks[1])
        work(on: other, for: 60)
        try expectFirst(other)
    }

    @Test func focusFromYesterdayDoesNotMakeAShortBlockCount() throws {
        let tasks = try undatedPair()
        work(on: tasks[1], for: 30)
        clock.advance(by: 24 * 3_600)
        work(on: tasks[1], for: 30)
        try expectFirst(tasks[0])
        work(on: tasks[1], for: 30)
        try expectFirst(tasks[1])
    }

    private func undatedPair() throws -> [TaskItem] {
        let first = try #require(engine.addTask(title: "First", importanceScore: 0.9))
        return [first, try #require(engine.addTask(title: "Timed", importanceScore: 0.2))]
    }

    private func work(on task: TaskItem, for seconds: TimeInterval) {
        engine.startMenuBarTimer(for: task.id)
        clock.advance(by: seconds)
        engine.stopFocusSession()
        clock.advance(by: 5)
    }

    private func expectFirst(_ task: TaskItem, _ location: SourceLocation = #_sourceLocation) throws {
        let now = clock.now()
        let app = engine.planningTaskGroups(for: engine.rankedPlan(at: now), at: now, calendar: calendar)
        #expect(app.main.first?.title == task.title, "Tasks page", sourceLocation: location)
        let widget = engine.taskWidgetSnapshot(calendar: calendar)
        let first = widget.taskGroups(at: now, calendar: calendar).main.first
        #expect(first?.title == task.title, "Widget", sourceLocation: location)
    }
}
