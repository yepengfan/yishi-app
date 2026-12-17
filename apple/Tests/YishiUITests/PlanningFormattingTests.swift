import Foundation
import Testing
@testable import YishiUI

struct PlanningFormattingTests {
    @Test(arguments: [
        ("en", "Later · 1", "Jan 4", "Jan 6"),
        ("zh-Hans", "稍后 · 1 项", "1月4日", "1月6日")
    ])
    func sectionsAndDatesUseTheTasksPageStrings(
        language: String, laterTitle: String, overdueDate: String, futureDate: String
    ) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let today = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 5)))
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: today))
        let locale = Locale(identifier: language)

        #expect(PlanningFormatting.laterSectionTitle(count: 1, locale: locale) == laterTitle)
        #expect(PlanningFormatting.taskDayLabel(
            yesterday, relativeTo: today, calendar: calendar, locale: locale
        ) == overdueDate)
        #expect(PlanningFormatting.taskDayLabel(
            tomorrow, relativeTo: today, calendar: calendar, locale: locale, showsCalendarDate: true
        ) == futureDate)
    }
}
