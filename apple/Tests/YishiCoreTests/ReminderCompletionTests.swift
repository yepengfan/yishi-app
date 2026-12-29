import Foundation
import Testing
@testable import YishiCore

/// Mark Complete on a reminder can run in an app that was suspended while a block ended.
@MainActor
struct ReminderCompletionTests {
    private let evening = Date(timeIntervalSince1970: 1_767_650_400) // 2026-01-05 22:00 UTC
    private let clock: ManualFocusClock
    private let engine: PomodoroEngine

    init() {
        clock = ManualFocusClock(initialDate: evening)
        engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
    }

    @Test func completionHasTheTimeOfTheTapAndTheBlockIsRecorded() throws {
        let task = try focusingTask()
        let morning = evening.addingTimeInterval(11 * 3_600)
        clock.set(morning)
        engine.completeReminderTask(task.id)
        #expect(engine.tasks.first { $0.id == task.id }?.completedAt == morning)
        #expect(engine.sessions.map(\.endedAt) == [evening.addingTimeInterval(25 * 60)])
        #expect(engine.sessions.map(\.actualSeconds) == [25 * 60])
        #expect(engine.phase == .ready)
        #expect(engine.systemLiveActivitySnapshot() == nil)
    }

    @Test func theNextOccurrenceIsNotOverdue() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let task = try focusingTask(repeats: calendar)
        clock.set(evening.addingTimeInterval(3 * 86_400 - 13 * 3_600)) // 2026-01-08 09:00 UTC
        engine.completeReminderTask(task.id)
        let next = try #require(engine.incompleteTasks.first?.deadline)
        #expect(next == TaskItem.encodedAllDayDeadline(for: evening.addingTimeInterval(4 * 86_400), calendar: calendar))
    }

    @Test func aRunningBlockEndsAtTheTap() throws {
        let task = try focusingTask()
        clock.advance(by: 600)
        engine.completeReminderTask(task.id)
        #expect(engine.sessions.map(\.actualSeconds) == [600])
        #expect(engine.tasks.first { $0.id == task.id }?.completedAt == clock.now())
    }

    private func focusingTask(repeats calendar: Calendar? = nil) throws -> TaskItem {
        if let calendar { engine.deviceCalendar = { calendar } }
        let deadline = calendar.map { TaskItem.encodedAllDayDeadline(for: evening, calendar: $0) }
        let task = try #require(engine.addTask(
            title: "Report", deadline: deadline, isDueAllDay: calendar != nil,
            repeatRule: calendar.map { _ in TaskRepeatRule(.daily) }, calendar: calendar ?? .current
        ))
        engine.startMenuBarTimer(for: task.id)
        return task
    }
}
