import Foundation
import Testing
@testable import YishiCore

struct ScheduleDaySelectionTests {
    @Test func followsTheCurrentDayAfterReturningToToday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 2, day: 15, hour: 12)))
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: now))
        var selection = ScheduleDaySelection()

        selection.select(tomorrow, now: now, calendar: calendar)
        #expect(selection.day(at: now, calendar: calendar) == calendar.startOfDay(for: tomorrow))

        selection.select(now, now: now, calendar: calendar)
        #expect(selection.day(at: tomorrow, calendar: calendar) == calendar.startOfDay(for: tomorrow))
    }

    @Test func stepsAcrossALocalDayShortenedByDaylightSavingTime() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12)))
        let tomorrowStart = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 9)))
        var selection = ScheduleDaySelection()

        selection.step(1, now: now, calendar: calendar)
        #expect(selection.day(at: now, calendar: calendar) == tomorrowStart)
        selection.step(-1, now: now, calendar: calendar)
        #expect(selection.day(at: now, calendar: calendar) == calendar.startOfDay(for: now))
    }

    @Test func onlyReturningToTodayAsksForTheHoursAroundNow() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 2, day: 15, hour: 12)))
        var selection = ScheduleDaySelection()

        selection.step(1, now: now, calendar: calendar)
        selection.step(-1, now: now, calendar: calendar)
        selection.select(now, now: now, calendar: calendar)
        #expect(selection.nowRequests == 0)

        selection.step(3, now: now, calendar: calendar)
        selection.returnToToday()
        #expect(selection.isToday(at: now, calendar: calendar))
        #expect(selection.nowRequests == 1)
        selection.returnToToday()
        #expect(selection.nowRequests == 2)
    }
}
