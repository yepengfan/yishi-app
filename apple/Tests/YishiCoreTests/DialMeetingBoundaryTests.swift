import Foundation
import Testing
@testable import YishiCore

@Suite("Braun Dial Meeting Boundary & Ghost Overlaps")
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

    @Test("Projects next-60-minute meetings onto Braun dial arcs with boundary alignment and overlap")
    func projectsDialMeetingBoundarySnapshot() {
        let now = makeDate(hour: 13, minute: 0)
        let archReview = makeEvent(
            id: "arch",
            title: "Product Architecture Review",
            start: makeDate(hour: 13, minute: 35),
            end: makeDate(hour: 14, minute: 20)
        )
        let farMeeting = makeEvent(
            id: "far",
            title: "Evening Sync",
            start: makeDate(hour: 14, minute: 30),
            end: makeDate(hour: 15, minute: 0)
        )

        let clearSnapshot = DayTimelineEngine.dialMeetingSnapshot(
            now: now,
            selectedDurationSeconds: 25 * 60,
            busyEvents: [archReview, farMeeting]
        )
        #expect(clearSnapshot.meetingArcs.count == 1)
        #expect(clearSnapshot.meetingArcs[0].startMinute == 35)
        #expect(clearSnapshot.meetingArcs[0].endMinute == 60)
        #expect(!clearSnapshot.meetingArcs[0].hasOverlap)
        #expect(clearSnapshot.nearestBoundaryMinute == 35)
        #expect(clearSnapshot.bufferMinutesBeforeMeeting == 10)
        #expect(!clearSnapshot.isColliding)
        #expect(!clearSnapshot.isAlignedToBoundary)

        let alignedSnapshot = DayTimelineEngine.dialMeetingSnapshot(
            now: now,
            selectedDurationSeconds: 35 * 60,
            busyEvents: [archReview, farMeeting]
        )
        #expect(alignedSnapshot.isAlignedToBoundary)
        #expect(!alignedSnapshot.isColliding)
        #expect(alignedSnapshot.bufferMinutesBeforeMeeting == 0)

        let collidingSnapshot = DayTimelineEngine.dialMeetingSnapshot(
            now: now,
            selectedDurationSeconds: 45 * 60,
            busyEvents: [archReview, farMeeting]
        )
        #expect(collidingSnapshot.isColliding)
        #expect(collidingSnapshot.collidingMeetingTitle == "Product Architecture Review")
        #expect(collidingSnapshot.overlapMinutes == 10)
        #expect(collidingSnapshot.meetingArcs[0].overlapStartMinute == 35)
        #expect(collidingSnapshot.meetingArcs[0].overlapEndMinute == 45)
    }

    @Test("Gentle magnetic snap snaps within +/-2m of boundary and releases smoothly outside tolerance")
    func magneticDialSnapBehavior() {
        let snapBelow = DayTimelineEngine.snappedDialMinutes(rawMinutes: 33.2, boundaryMinute: 35)
        #expect(snapBelow == DialSnapResult(minutes: 35, snappedToBoundary: true))

        let snapAbove = DayTimelineEngine.snappedDialMinutes(rawMinutes: 36.8, boundaryMinute: 35)
        #expect(snapAbove == DialSnapResult(minutes: 35, snappedToBoundary: true))

        let pulledPast = DayTimelineEngine.snappedDialMinutes(rawMinutes: 37.5, boundaryMinute: 35)
        #expect(pulledPast == DialSnapResult(minutes: 38, snappedToBoundary: false))

        let clampedLow = DayTimelineEngine.snappedDialMinutes(rawMinutes: 1.0, boundaryMinute: 35)
        #expect(clampedLow == DialSnapResult(minutes: 5, snappedToBoundary: false))

        let clampedHigh = DayTimelineEngine.snappedDialMinutes(rawMinutes: 72.0, boundaryMinute: 35)
        #expect(clampedHigh == DialSnapResult(minutes: 60, snappedToBoundary: false))
    }

    @Test("Flooring boundary and buffer avoids false collision when now has non-zero seconds")
    func nonZeroSecondsBoundarySnapNeverCollides() {
        let now = makeDate(hour: 13, minute: 0, second: 20)
        let meeting = makeEvent(
            id: "sec-test",
            title: "Design Review",
            start: makeDate(hour: 13, minute: 35, second: 0),
            end: makeDate(hour: 14, minute: 15, second: 0)
        )

        // Meeting is 34m 40s away: boundary must floor to 34 (never round up to 35).
        let preview = DayTimelineEngine.dialMeetingSnapshot(
            now: now,
            selectedDurationSeconds: 25 * 60,
            busyEvents: [meeting]
        )
        #expect(preview.nearestBoundaryMinute == 34)

        // Selecting that exact 34m boundary leaves 40s gap -> must NOT collide and must align cleanly.
        let snapped = DayTimelineEngine.dialMeetingSnapshot(
            now: now,
            selectedDurationSeconds: 34 * 60,
            busyEvents: [meeting]
        )
        #expect(!snapped.isColliding)
        #expect(snapped.overlapMinutes == 0)
        #expect(snapped.bufferMinutesBeforeMeeting == 0)
        #expect(snapped.isAlignedToBoundary)
    }

    @Test("Sub-minute and short remaining active durations never inflate into false dial collisions")
    func remainingDurationDuringActiveSessionAvoidsFalseCollision() {
        let now = makeDate(hour: 13, minute: 0, second: 0)
        let upcomingSoon = makeEvent(
            id: "soon",
            title: "Standup",
            start: makeDate(hour: 13, minute: 0, second: 45),
            end: makeDate(hour: 13, minute: 15, second: 0)
        )

        // 30 seconds remaining finishes 15s before the meeting at 13:00:45 -> must NOT inflate to 60s.
        let snapshot = DayTimelineEngine.dialMeetingSnapshot(
            now: now,
            selectedDurationSeconds: 30,
            busyEvents: [upcomingSoon]
        )
        #expect(!snapshot.isColliding)
        #expect(snapshot.overlapMinutes == 0)
        #expect(snapshot.meetingArcs.first?.hasOverlap == false)
    }
}
