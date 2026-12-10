import Foundation
import Testing
@testable import YishiCore

@Suite("Ghost Overlaps")
struct DialMeetingBoundaryTests {
    private static let fixedCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    private func makeDate(hour: Int, minute: Int = 0, second: Int = 0) -> Date {
        let components = DateComponents(
            timeZone: Self.fixedCalendar.timeZone,
            year: 2026,
            month: 12,
            day: 9,
            hour: hour,
            minute: minute,
            second: second
        )
        return Self.fixedCalendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    private func makeEvent(
        id: String,
        title: String,
        start: Date,
        end: Date
    ) -> CalendarEvent {
        CalendarEvent(
            id: id,
            title: title,
            startDate: start,
            endDate: end,
            calendarID: "cal-google",
            calendarTitle: "Work",
            accountName: "Google",
            sourceKind: .google
        )
    }

    @Test("Computes exact conflict overlap slices for frameless ghost Pomodoro blocks")
    func computesExactConflictOverlapSlices() {
        let now = makeDate(hour: 13, minute: 0)
        let m1 = makeEvent(id: "m1", title: "Standup", start: makeDate(hour: 13, minute: 15), end: makeDate(hour: 13, minute: 25))
        let m2 = makeEvent(
            id: "m2",
            title: "Design Sync",
            start: makeDate(hour: 13, minute: 40),
            end: makeDate(hour: 14, minute: 10)
        )
        let m3 = makeEvent(
            id: "m3",
            title: "Late Sync",
            start: makeDate(hour: 15, minute: 0),
            end: makeDate(hour: 15, minute: 30)
        )

        let slices = DayTimelineEngine.conflictOverlapIntervals(
            for: now,
            durationSeconds: 45 * 60,
            busyEvents: [m1, m2, m3]
        )

        #expect(slices.count == 2)
        #expect(slices[0] == DateInterval(start: makeDate(hour: 13, minute: 15), end: makeDate(hour: 13, minute: 25)))
        #expect(slices[1] == DateInterval(start: makeDate(hour: 13, minute: 40), end: makeDate(hour: 13, minute: 45)))

        let clearSlices = DayTimelineEngine.conflictOverlapIntervals(
            for: now,
            durationSeconds: 15 * 60,
            busyEvents: [m1, m2, m3]
        )
        #expect(clearSlices.isEmpty)
    }
}
