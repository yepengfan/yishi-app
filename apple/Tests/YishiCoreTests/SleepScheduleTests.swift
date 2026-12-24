import Foundation
import Testing
@testable import YishiCore

@Suite("Sleep schedule")
struct SleepScheduleTests {
    private func calendar(_ zone: String = "UTC") throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    private func day(_ calendar: Calendar, _ year: Int, _ month: Int, _ day: Int) throws -> DateInterval {
        let date = try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
        return try #require(calendar.dateInterval(of: .day, for: date))
    }

    /// Sleep on one day, in minutes since the day began.
    private func minutes(_ schedule: SleepSchedule, on day: DateInterval, _ calendar: Calendar) -> [ClosedRange<Double>] {
        schedule.intervals(in: day, calendar: calendar).map {
            ($0.start.timeIntervalSince(day.start) / 60)...($0.end.timeIntervalSince(day.start) / 60)
        }
    }

    @Test func defaultsToElevenUntilSeven() throws {
        let calendar = try calendar()
        #expect(SleepSchedule() == SleepSchedule(bedtime: 23 * 60, wakeTime: 7 * 60))
        #expect(minutes(SleepSchedule(), on: try day(calendar, 2026, 12, 20), calendar) == [0...420, 1380...1440])
    }

    @Test func bedtimeAfterMidnightIsOneStretch() throws {
        let calendar = try calendar()
        let schedule = SleepSchedule(bedtime: 90, wakeTime: 9 * 60)
        #expect(minutes(schedule, on: try day(calendar, 2026, 12, 20), calendar) == [90...540])
    }

    @Test func equalTimesMeanNoSleep() throws {
        let calendar = try calendar()
        let schedule = SleepSchedule(bedtime: 23 * 60, wakeTime: 23 * 60)
        #expect(schedule.intervals(in: try day(calendar, 2026, 12, 20), calendar: calendar).isEmpty)
    }

    @Test func midnightEndsTouchTheDayWithoutAnEmptyStretch() throws {
        let calendar = try calendar()
        let day = try day(calendar, 2026, 12, 20)
        #expect(minutes(SleepSchedule(bedtime: 0, wakeTime: 480), on: day, calendar) == [0...480])
        #expect(minutes(SleepSchedule(bedtime: 1320, wakeTime: 0), on: day, calendar) == [1320...1440])
    }

    @Test func wallClockTimesHoldOnDaylightSavingDays() throws {
        let calendar = try calendar("America/Los_Angeles")
        let spring = try day(calendar, 2026, 3, 8), autumn = try day(calendar, 2026, 11, 1)
        #expect(minutes(SleepSchedule(), on: spring, calendar) == [0...360, 1320...1380])
        #expect(minutes(SleepSchedule(), on: autumn, calendar) == [0...480, 1440...1500])
        // 2:30 does not exist in spring, so the wake time moves to the next real minute.
        #expect(minutes(SleepSchedule(bedtime: 60, wakeTime: 150), on: spring, calendar) == [60...120])
    }

    @Test func timesOutsideOneDayWrap() {
        #expect(SleepSchedule(bedtime: 1500, wakeTime: -60) == SleepSchedule(bedtime: 60, wakeTime: 1380))
    }
}
