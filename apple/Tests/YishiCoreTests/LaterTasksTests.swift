import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("Later tasks by day")
struct LaterTasksTests {
    private func calendar(_ timeZone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: timeZone))
        return calendar
    }

    private func date(_ value: String) throws -> Date {
        try Date(value, strategy: .iso8601)
    }

    private func task(_ title: String, due: String, allDay: Bool = false) throws -> TaskItem {
        TaskItem(title: title, deadline: try date(due), isDueAllDay: allDay)
    }

    /// Each day with its titles, as "2027-01-02: Report, Demo".
    private func days(_ tasks: [TaskItem], at now: String, calendar: Calendar) throws -> [String] {
        let now = try date(now)
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        engine.tasks = tasks
        return engine.laterTaskDays(at: now, calendar: calendar).map { day in
            let style = Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day()
            #expect(day.day == calendar.startOfDay(for: day.day))
            return "\(day.day.formatted(style)): \(day.tasks.map(\.task.title).joined(separator: ", "))"
        }
    }

    @Test func aDayStartsAtMidnightOfTheDevice() throws {
        let tasks = [
            try task("Last minute", due: "2027-01-02T15:59:59Z"), try task("Midnight", due: "2027-01-02T16:00:00Z"),
            try task("Whole day", due: "2027-01-04T00:00:00Z", allDay: true),
        ]
        // The same moments are one day in Los Angeles. A whole day keeps its date in every time zone.
        #expect(try days(tasks, at: "2027-01-01T10:00:00Z", calendar: calendar("Asia/Shanghai"))
            == ["2027-01-02: Last minute", "2027-01-03: Midnight", "2027-01-04: Whole day"])
        #expect(try days(tasks, at: "2027-01-01T10:00:00Z", calendar: calendar("America/Los_Angeles"))
            == ["2027-01-02: Last minute, Midnight", "2027-01-04: Whole day"])
    }

    @Test func tomorrowLeavesAtMidnight() throws {
        let calendar = try calendar("Europe/London")
        let tasks = [
            try task("Early", due: "2027-01-02T00:30:00Z"), try task("Whole day", due: "2027-01-02T00:00:00Z", allDay: true),
            try task("Next", due: "2027-01-03T08:00:00Z"), TaskItem(title: "Undated"),
            TaskItem(title: "Done", deadline: try date("2027-01-03T08:00:00Z"), isCompleted: true),
        ]
        #expect(try days(tasks, at: "2027-01-01T23:59:59Z", calendar: calendar)
            == ["2027-01-02: Whole day, Early", "2027-01-03: Next"])
        #expect(try days(tasks, at: "2027-01-02T00:00:00Z", calendar: calendar) == ["2027-01-03: Next"])
    }

    /// In Los Angeles the clocks go forward on March 14 and back on November 7, so the days have 23 and 25 hours.
    @Test func daysWithAClockChangeStayWhole() throws {
        let calendar = try calendar("America/Los_Angeles")
        let short = [
            try task("Next day", due: "2027-03-15T07:30:00Z"), try task("Late", due: "2027-03-15T06:30:00Z"),
            try task("Early", due: "2027-03-14T08:30:00Z"),
        ]
        #expect(try days(short, at: "2027-03-13T20:00:00Z", calendar: calendar)
            == ["2027-03-14: Early, Late", "2027-03-15: Next day"])
        let long = [
            try task("Next day", due: "2027-11-08T08:30:00Z"), try task("Late", due: "2027-11-08T07:30:00Z"),
            try task("Early", due: "2027-11-07T07:30:00Z"),
        ]
        #expect(try days(long, at: "2027-11-06T20:00:00Z", calendar: calendar)
            == ["2027-11-07: Early, Late", "2027-11-08: Next day"])
    }

    @Test func theYearChangesBetweenTwoDays() throws {
        let tasks = [
            try task("New year", due: "2027-01-01T00:00:00Z", allDay: true), try task("Same date", due: "2027-12-31T12:00:00Z"),
            try task("Old year", due: "2026-12-31T23:59:00Z"),
        ]
        #expect(try days(tasks, at: "2026-12-30T12:00:00Z", calendar: calendar("GMT"))
            == ["2026-12-31: Old year", "2027-01-01: New year", "2027-12-31: Same date"])
    }
}
