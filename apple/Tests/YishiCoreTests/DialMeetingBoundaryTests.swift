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

    private struct Fit: Sendable, CustomTestStringConvertible {
        let secondsToMeeting: TimeInterval
        let planned: Int
        let expected: Int?

        var testDescription: String { "\(secondsToMeeting) seconds before a meeting, \(planned) minutes planned" }
    }

    @Test("The length that ends before a meeting stays on the dial and below the planned length", arguments: [
        Fit(secondsToMeeting: 90, planned: 25, expected: 1),
        Fit(secondsToMeeting: 60, planned: 25, expected: 1),
        Fit(secondsToMeeting: 59, planned: 25, expected: nil),
        Fit(secondsToMeeting: 0, planned: 25, expected: nil),
        Fit(secondsToMeeting: -300, planned: 25, expected: nil),
        Fit(secondsToMeeting: 29 * 60 + 40, planned: 45, expected: 29),
        Fit(secondsToMeeting: 25 * 60 - 1, planned: 25, expected: 24),
        Fit(secondsToMeeting: 25 * 60, planned: 25, expected: nil)
    ])
    private func fittingLength(fit: Fit) {
        let now = makeDate(hour: 13)
        let start = now.addingTimeInterval(fit.secondsToMeeting)
        let review = makeEvent(id: "review", title: "Review", start: start, end: start.addingTimeInterval(45 * 60))
        let inspection = DayTimelineEngine.ribbonInspection(
            inspectStart: now, durationSeconds: Double(fit.planned * 60), now: now, busyEvents: [review]
        )
        #expect(inspection.fittingMinutes == fit.expected)
    }

    @Test("A meeting in a window that is over leaves nothing to shorten")
    func pastWindowHasNoFittingLength() {
        let standup = makeEvent(
            id: "standup", title: "Standup", start: makeDate(hour: 12, minute: 40), end: makeDate(hour: 13)
        )
        let inspection = DayTimelineEngine.ribbonInspection(
            inspectStart: makeDate(hour: 12, minute: 30), durationSeconds: 25 * 60,
            now: makeDate(hour: 13), busyEvents: [standup]
        )
        #expect(inspection.fittingMinutes == nil)
    }
}
