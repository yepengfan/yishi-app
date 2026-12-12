import Foundation
import Testing
import YishiCore
@testable import YishiUI

struct TaskRepeatFormattingTests {
    @Test(arguments: [
        ("en", 1, "Weekly on Mon and Sat"),
        ("en", 2, "Every 2 weeks on Mon and Sat"),
        ("zh-Hans", 1, "每周一、六"),
        ("zh-Hans", 2, "每 2 周的周一、六"),
    ])
    func weeklyLabelsFollowTheIntervalAndLocale(language: String, interval: Int, expected: String) {
        var calendar = Calendar(identifier: .iso8601)
        calendar.firstWeekday = 2
        let rule = TaskRepeatRule(.custom, frequency: .week, interval: interval, weekdays: [.monday, .saturday])
        let schedule = TaskRecurrenceSchedule(rule: rule, anchor: .distantPast, calendar: calendar)
        #expect(TaskRepeatFormatting.label(for: schedule, calendar: calendar, locale: Locale(identifier: language)) == expected)
    }

    @Test(arguments: [
        ("en", TaskRepeatFrequency.day, 1, "Daily"),
        ("en", .month, 2, "Every 2 months"),
        ("en", .week, 1, "Weekly"),
        ("zh-Hans", .week, 1, "每周"),
        ("zh-Hans", .year, 1, "每年"),
        ("zh-Hans", .day, 2, "每 2 天"),
    ])
    func cadenceSummary(language: String, frequency: TaskRepeatFrequency, interval: Int, label: String) {
        let locale = Locale(identifier: language)
        #expect(frequency.intervalLabel(interval, locale: locale) == label)
    }

    @Test(arguments: [
        ("en", TaskRepeatFrequency.day, 1, "1 day"),
        ("en", .week, 2, "2 weeks"),
        ("en", .month, 1, "1 month"),
        ("en", .year, 2, "2 years"),
        ("zh-Hans", .day, 2, "2天"),
        ("zh-Hans", .week, 1, "1周"),
        ("zh-Hans", .month, 2, "2个月"),
        ("zh-Hans", .year, 1, "1年"),
    ])
    func editableIntervalIncludesUnit(language: String, frequency: TaskRepeatFrequency, interval: Int, value: String) {
        #expect(frequency.intervalValue(interval, locale: Locale(identifier: language)) == value)
    }

    @Test(arguments: [
        ("en_US", 0, "Today"), ("en_US", 1, "Tomorrow"), ("en_US", 2, "Mon"),
        ("en_US", 7, "Dec 19"), ("en_US", 21, "Jan 2, 2027"),
        ("zh-Hans", 0, "今天"), ("zh-Hans", 1, "明天"), ("zh-Hans", 2, "周一"),
        ("zh-Hans", 7, "12月19日"), ("zh-Hans", 21, "2027年1月2日"),
    ])
    func nextDateUsesRelativeDayAndYearOnlyWhenNeeded(language: String, offset: Int, expected: String) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Australia/Brisbane"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 19)))
        let next = try #require(calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)))
        let locale = Locale(identifier: language)
        let label = PlanningFormatting.taskDayLabel(next, relativeTo: now, calendar: calendar, locale: locale)
        #expect(label == expected)
    }
}
