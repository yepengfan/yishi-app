import Foundation
import Testing
@testable import YishiCore

/// Reloads count against a daily limit, so only a change that a widget shows may cause one.
@MainActor
struct WidgetReloadTests {
    private let clock: ManualFocusClock
    private let engine: PomodoroEngine
    private let calendar: Calendar
    private let first: TaskItem
    private let second: TaskItem

    init() throws {
        clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_767_603_600)) // 2026-01-05 09:00 UTC
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        self.calendar = calendar
        let due = clock.now().addingTimeInterval(10 * 3_600)
        first = try #require(engine.addTask(title: "First", importanceScore: 0.9, deadline: due, userOverrideMinutes: 120))
        second = try #require(engine.addTask(title: "Second", deadline: due, userOverrideMinutes: 60))
        self.engine = engine
    }

    @Test func aSaveWithoutAVisibleChangeDoesNotReload() throws {
        engine.startMenuBarTimer(for: second.id)
        clock.advance(by: 120)
        engine.stopFocusSession()
        #expect(try !reloads(after: 1) {})
        #expect(try !reloads(after: 600) { engine.selectDuration(minutes: 40) })
    }

    @Test func theComparisonLeavesOutOnlyTheTimeAxis() throws {
        let stored = try storedSnapshot()
        clock.advance(by: 600)
        let current = engine.taskWidgetSnapshot(calendar: calendar)
        #expect(current != stored)
        #expect(current.tasks.map(\.radarX) != stored.tasks.map(\.radarX))
        #expect(!current.needsReload(after: stored, at: clock.now(), calendar: calendar))
        #expect(current.needsReload(after: nil, at: clock.now(), calendar: calendar))
    }

    @Test func sessionsTooOldForAWidgetDoNotReload() throws {
        engine.startMenuBarTimer(for: second.id)
        clock.advance(by: 600)
        engine.completeTask(second.id)
        clock.advance(by: 30 * 3_600)
        let stored = try storedSnapshot()
        clock.advance(by: 19 * 3_600)
        let current = engine.taskWidgetSnapshot(calendar: calendar)
        #expect(current.focusRecord != stored.focusRecord)
        #expect(!current.needsReload(after: stored, at: clock.now(), calendar: calendar))
    }

    @Test func everyChangeOfATaskReloads() throws {
        #expect(try reloads { engine.addTask(title: "Third", select: false) })
        #expect(try reloads { rename(first, to: "Renamed") })
        #expect(try reloads { engine.updateImportance(for: first.id, importanceScore: 0.7) })
        #expect(try reloads { engine.setUserOverrideMinutes(for: first.id, minutes: 150) })
        #expect(try reloads { rename(first, to: "Renamed", steps: [TaskStep(title: "Draft", order: 0)]) })
        #expect(try reloads { rename(first, to: "Renamed", due: clock.now().addingTimeInterval(3_600)) })
        #expect(try reloads { engine.setTodayTaskOrder(try todayReversed(), calendar: calendar) })
        #expect(try reloads { engine.restoreAutomaticTodayTaskOrder(calendar: calendar) })
        #expect(try reloads { engine.completeTask(first.id) })
        #expect(try reloads { engine.restoreTask(first.id) })
        #expect(try reloads { engine.deleteTask(first.id) })
    }

    @Test func everyChangeOfTheTimerReloads() throws {
        engine.settings = FocusSettings(focusMinutes: 25, breakMinutes: 5)
        #expect(try reloads { engine.startMenuBarTimer(for: second.id) })
        #expect(try !reloads(after: 60) {})
        #expect(try reloads(after: 60) { engine.pauseFocus() })
        #expect(try reloads(after: 60) { engine.resumeFocus() })
        #expect(try reloads(after: 25 * 60) { engine.tick() })
        #expect(try reloads(after: 60) { engine.skipBreak() })
        #expect(try reloads { engine.startMenuBarTimer(for: second.id) })
        #expect(try reloads(after: 120) { engine.stopFocusSession() })
    }

    /// Time alone can also move a task to the urgent side. That changes its place in the list.
    @Test func aNewQuadrantReloads() throws {
        let later = try #require(engine.addTask(
            title: "Calm", deadline: clock.now().addingTimeInterval(20 * 3_600), userOverrideMinutes: 25, select: false
        ))
        #expect(engine.rankedPlan().first { $0.id == later.id }?.isUrgent == false)
        #expect(try reloads(after: 15 * 3_600) {})
    }

    private func rename(_ task: TaskItem, to title: String, due: Date? = nil, steps: [TaskStep]? = nil) {
        engine.updateTask(
            task.id, title: title, importanceScore: 0.8, deadline: due ?? task.deadline, userOverrideMinutes: 180, steps: steps
        )
    }

    private func todayReversed() throws -> [UUID] {
        engine.planningTaskGroups(for: engine.rankedPlan(), at: clock.now(), calendar: calendar).today.map(\.id).reversed()
    }

    private func reloads(after seconds: TimeInterval = 0, _ change: () throws -> Void) throws -> Bool {
        let stored = try storedSnapshot()
        clock.advance(by: seconds)
        try change()
        return engine.taskWidgetSnapshot(calendar: calendar).needsReload(after: stored, at: clock.now(), calendar: calendar)
    }

    /// The store compares with what it reads back from its file.
    private func storedSnapshot() throws -> TaskWidgetSnapshot {
        let data = try JSONEncoder().encode(engine.taskWidgetSnapshot(calendar: calendar))
        return try JSONDecoder().decode(TaskWidgetSnapshot.self, from: data)
    }
}
