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
        var due = DueChoice()
        due.choose(.nextMonday, now: now, calendar: calendar)
        let date = try #require(due.date)
        #expect(calendar.dateComponents([.month, .day, .hour], from: date) == DateComponents(month: 12, day: monday, hour: 18))
        #expect(due.deadline(calendar: calendar) == TaskItem.encodedAllDayDeadline(for: date, calendar: calendar))
        // On a Sunday the next day has two names. The nearer one wins.
        #expect(due.day(now: now, calendar: calendar) == (today == 13 ? .tomorrow : .nextMonday))
    }

    @Test("A day has the all-day reminder and a chosen time has the reminder at that time")
    func reminders() throws {
        let calendar = try calendar()
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        #expect(DueChoice().defaultReminder == nil)
        #expect(DueChoice().deadline(calendar: calendar) == nil)
        for day in [DueChoice.Day.today, .tomorrow, .nextMonday] {
            var due = DueChoice()
            due.choose(day, now: now, calendar: calendar)
            #expect(due.isAllDay)
            #expect(due.defaultReminder == .dayAtNine)
        }
        var due = DueChoice()
        due.choose(.other, now: now, calendar: calendar)
        #expect(!due.isAllDay)
        #expect(due.defaultReminder == .atTime)
        let date = try #require(due.date)
        #expect(due.deadline(calendar: calendar) == date)
        #expect(calendar.component(.hour, from: date) == 18)
        #expect(calendar.isDate(date, inSameDayAs: now.addingTimeInterval(86_400)))
        due.choose(.none, now: now, calendar: calendar)
        #expect(due == DueChoice())
    }

    @Test("A pasted title becomes one line")
    func singleLine() {
        var draft = QuickAddDraft()
        draft.title = "  Write\nthe review \n"
        #expect(draft.trimmedTitle == "Write the review")
    }
}

struct DueChoiceTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Australia/Sydney") ?? .gmt
        return calendar
    }

    @Test func aSavedTaskOpensOnItsDay() throws {
        let calendar = calendar
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 10)))
        func task(day: Int, hour: Int?) throws -> TaskItem {
            let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour ?? 0)))
            return TaskItem(
                title: "Report", deadline: hour == nil ? TaskItem.encodedAllDayDeadline(for: date, calendar: calendar) : date,
                isDueAllDay: hour == nil
            )
        }
        for (day, expected) in [(8, DueChoice.Day.other), (9, .today), (10, .tomorrow), (14, .nextMonday), (15, .other)] {
            for hour in [nil, 11] {
                let task = try task(day: day, hour: hour)
                let due = DueChoice(task, calendar: calendar)
                #expect(due.day(now: now, calendar: calendar) == expected)
                #expect(due.isAllDay == (hour == nil))
                #expect(due.deadline(calendar: calendar) == task.deadline)
            }
        }
        #expect(DueChoice(TaskItem(title: "Idea"), calendar: calendar) == DueChoice())
    }

    @Test func aChosenDayStaysThatDayAfterMidnight() throws {
        let calendar = calendar
        let evening = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 23, minute: 59)))
        var due = DueChoice()
        due.choose(.tomorrow, now: evening, calendar: calendar)
        let deadline = due.deadline(calendar: calendar)
        let after = evening.addingTimeInterval(120)
        #expect(due.day(now: after, calendar: calendar) == .today)
        #expect(due.deadline(calendar: calendar) == deadline)
    }

    @Test func aPickedDateKeepsItsRowOnEveryDay() throws {
        let calendar = calendar
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 10)))
        var due = DueChoice()
        due.choose(.other, now: now, calendar: calendar)
        due.date = now
        #expect(due.day(now: now, calendar: calendar) == .other)
        due.choose(.today, now: now, calendar: calendar)
        #expect(due.day(now: now, calendar: calendar) == .today)
        #expect(due.date == now)
    }
}
