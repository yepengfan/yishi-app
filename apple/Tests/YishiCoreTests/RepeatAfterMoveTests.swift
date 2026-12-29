import Foundation
import Testing
@testable import YishiCore

/// A repeating all-day task follows the day of the device, also after a move to another time zone.
@MainActor
struct RepeatAfterMoveTests {
    struct Move: Sendable, CustomTestStringConvertible {
        let home: String, away: String, hour: Int
        var testDescription: String { "\(home) to \(away) at \(hour):00" }
    }

    nonisolated static let moves = [
        Move(home: "Australia/Brisbane", away: "Asia/Shanghai", hour: 22),
        Move(home: "America/New_York", away: "America/Los_Angeles", hour: 21),
        Move(home: "America/New_York", away: "Asia/Shanghai", hour: 9),
        Move(home: "Asia/Shanghai", away: "Pacific/Auckland", hour: 1),
        Move(home: "Asia/Shanghai", away: "Asia/Shanghai", hour: 23)
    ]

    @Test(arguments: moves)
    func aDailyTaskIsDueOnEachOfTenDays(move: Move) throws {
        #expect(try deadlines(.daily, move: move) == (0..<10).map { try day(.day, $0) })
    }

    @Test(arguments: moves)
    func weeklyAndMonthlyTasksKeepTheirDay(move: Move) throws {
        #expect(try deadlines(.weekly, move: move) == (0..<10).map { try day(.day, $0 * 7) })
        #expect(try deadlines(.monthly, move: move) == (0..<10).map { try day(.month, $0) })
    }

    @Test(arguments: moves)
    func aLateCompletionSkipsTheMissedDays(move: Move) throws {
        let away = try calendar(move.away)
        let engine = try engine(.daily, move: move, at: try evening(day(.day, 3), move.hour, away))
        engine.completeTask(try #require(engine.incompleteTasks.first).id)
        #expect(engine.incompleteTasks.first?.deadline == (try day(.day, 4)))
    }

    /// The time of a timed task still belongs to the zone where its rule was made.
    @Test func aTimedTaskKeepsItsRule() throws {
        let home = try calendar("Australia/Brisbane")
        let due = try evening(day(.day, 0), 23, home)
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: due), store: InMemoryFocusStore())
        engine.deviceCalendar = { [away = try calendar("Asia/Shanghai")] in away }
        let task = try #require(engine.addTask(
            title: "Call", deadline: due, repeatRule: TaskRepeatRule(.daily), calendar: home
        ))
        engine.completeTask(task.id)
        #expect(engine.incompleteTasks.first?.deadline == due.addingTimeInterval(86_400))
    }

    /// Completes the task ten times, each on the day it is due where the person is now.
    private func deadlines(_ preset: TaskRepeatPreset, move: Move) throws -> [Date] {
        let away = try calendar(move.away)
        let clock = ManualFocusClock(initialDate: try evening(day(.day, 0), move.hour, away))
        let engine = try engine(preset, move: move, at: clock.now(), clock: clock)
        return try (0..<10).map { _ in
            let task = try #require(engine.incompleteTasks.first)
            let due = try #require(task.deadline)
            clock.set(try evening(due, move.hour, away))
            engine.completeTask(task.id)
            return due
        }
    }

    private func engine(
        _ preset: TaskRepeatPreset, move: Move, at now: Date, clock: ManualFocusClock? = nil
    ) throws -> PomodoroEngine {
        let away = try calendar(move.away)
        let engine = PomodoroEngine(clock: clock ?? ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        engine.deviceCalendar = { away }
        _ = try #require(engine.addTask(
            title: "Vitamins", deadline: try day(.day, 0), isDueAllDay: true, repeatRule: TaskRepeatRule(preset),
            calendar: try calendar(move.home)
        ))
        return engine
    }

    /// All-day deadlines are stored as midnight UTC. The first is 20 December 2026.
    private func day(_ component: Calendar.Component, _ offset: Int) throws -> Date {
        let utc = try calendar("GMT")
        let first = try #require(utc.date(from: DateComponents(year: 2026, month: 12, day: 20)))
        return try #require(utc.date(byAdding: component, value: offset, to: first))
    }

    private func evening(_ day: Date, _ hour: Int, _ calendar: Calendar) throws -> Date {
        let local = TaskItem.localDate(forEncodedAllDay: day, calendar: calendar)
        return try #require(calendar.date(bySettingHour: hour, minute: 0, second: 0, of: local))
    }

    private func calendar(_ zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }
}
