import Foundation
import Testing
@testable import YishiCore

struct QuickAddDraftTests {
    private func calendar(_ zone: String = "Australia/Sydney") throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    @Test("Next Monday is always after today", arguments: [
        (7, 14), (8, 14), (12, 14), (13, 14), (14, 21),
    ])
    func nextMonday(today: Int, monday: Int) throws {
        // 7 December 2026 is a Monday, 13 December a Sunday.
        let calendar = try calendar()
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: today, hour: 23, minute: 30)))
        var draft = QuickAddDraft(now: now, calendar: calendar)
        draft.day = .nextMonday
        let due = try #require(draft.dueDay(now: now, calendar: calendar))
        #expect(calendar.dateComponents([.month, .day, .hour], from: due) == DateComponents(month: 12, day: monday, hour: 0))
        #expect(draft.deadline(now: now, calendar: calendar) == TaskItem.encodedAllDayDeadline(for: due, calendar: calendar))
    }

    @Test("A day has the all-day reminder and a chosen time has the reminder at that time")
    func reminders() throws {
        let calendar = try calendar()
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        var draft = QuickAddDraft(now: now, calendar: calendar)
        #expect(draft.reminder == nil)
        #expect(draft.deadline(now: now, calendar: calendar) == nil)
        for day in [QuickAddDraft.Day.today, .tomorrow, .nextMonday] {
            draft.day = day
            #expect(draft.isDueAllDay)
            #expect(draft.reminder == .dayAtNine)
        }
        draft.day = .other
        #expect(!draft.isDueAllDay)
        #expect(draft.reminder == .atTime)
        #expect(draft.deadline(now: now, calendar: calendar) == draft.otherDate)
        #expect(calendar.component(.hour, from: draft.otherDate) == 18)
        #expect(calendar.dateComponents([.day], from: now, to: draft.otherDate).day == 1
            || calendar.isDate(draft.otherDate, inSameDayAs: now.addingTimeInterval(86_400)))
    }

    @Test("A pasted title becomes one line")
    func singleLine() throws {
        var draft = QuickAddDraft(now: .now, calendar: try calendar())
        draft.title = "  Write\nthe review \n"
        #expect(draft.trimmedTitle == "Write the review")
    }
}
