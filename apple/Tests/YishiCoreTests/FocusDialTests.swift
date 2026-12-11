import Foundation
import Testing
@testable import YishiCore

struct FocusDialTests {
    private let start = Date(timeIntervalSince1970: 0)

    @Test("Drag converts clockwise angles to shorter duration and unwraps the bottom of the dial")
    func dragWraps() {
        var drag = FocusDial.Drag(startAngle: 170, durationMinutes: 25)
        #expect(drag.move(to: -172) == 22)
        #expect(drag.move(to: 176) == 24)
        #expect(drag.move(to: 170) == 25)
    }

    @Test("Duration rounds and clamps to one hour")
    func clampsDuration() {
        #expect(FocusDial.selection(rawMinutes: -20, targets: []).minutes == 1)
        #expect(FocusDial.selection(rawMinutes: 80, targets: []).minutes == 60)
        #expect(FocusDial.selection(rawMinutes: 24.6, targets: []).minutes == 25)
    }

    @Test("Drag finds real start and end boundaries and releases outside the snap zone")
    func snapsToMeetingBoundaries() {
        let meetings = [
            meeting("first", 10.5, 20.25),
            meeting("already started", -5, 4),
            meeting("continues past the dial", 40, 64),
        ]
        let targets = FocusDial.snapTargets(start: start, busyEvents: meetings)
        #expect(targets.map(\.minute) == [4, 10, 21, 40])
        #expect(FocusDial.selection(rawMinutes: 11.4, targets: targets).minutes == 10)
        #expect(FocusDial.selection(rawMinutes: 19.1, targets: targets).minutes == 21)
        #expect(!FocusDial.selection(rawMinutes: 12, targets: targets).snappedToBoundary)
    }

    @Test("Face rotates clockwise as time elapses and the slate band caps at a full circle")
    func mapsFaceAndOverrun() {
        let idle = FocusDial.Face(remainingSeconds: 25 * 60)
        #expect(idle.angle(for: 25) == 0)
        #expect(idle.angle(for: 0) == -150)
        #expect(idle.bandAngles == 0...150)

        let running = FocusDial.Face(remainingSeconds: 23 * 60 + 30)
        #expect(running.angle(for: 25) == 9)

        let overrun = FocusDial.Face(remainingSeconds: -4 * 60)
        #expect(overrun.angle(for: -4) == 0)
        #expect(overrun.angle(for: 0) == 24)
        #expect(overrun.bandAngles == -24...0)
        #expect(overrun.tickValues.contains(-5))
        #expect(FocusDial.Face(remainingSeconds: -65 * 60).bandAngles == -390 ... -30)
    }

    @Test("Meeting arcs clip to the first hour and stay fixed while adjusting")
    func meetingArcRange() {
        let meetings = [meeting("early", -5, 10), meeting("late", 55, 65), meeting("outside", 60, 70)]
        let arcs = FocusDial.meetingArcs(start: start, now: start, busyEvents: meetings)
        #expect(arcs == [-60...0, -360 ... -330])
        #expect(FocusDial.meetingRotation(sessionStart: start, now: start) == 0)
        #expect(FocusDial.meetingRotation(sessionStart: start, now: start.addingTimeInterval(600)) == 60)
    }

    @Test("A pause stops the countdown while a meeting advances with the calendar")
    func meetingArcAfterPause() {
        let resume = start.addingTimeInterval(15 * 60)
        let session = ActiveSessionContext(
            taskID: UUID(),
            taskTitle: "Design",
            startedAt: start,
            plannedSeconds: 25 * 60,
            accumulatedActiveSeconds: 5 * 60,
            lastResumedAt: resume
        )
        let remaining = session.plannedSeconds - session.elapsedActiveSeconds(at: resume)
        let face = FocusDial.Face(remainingSeconds: remaining)
        #expect(face.angle(for: 20) == 0)
        let arc = FocusDial.meetingArcs(start: start, now: resume, busyEvents: [meeting("Review", 20, 40)])[0]
        let rotation = FocusDial.meetingRotation(sessionStart: session.startedAt, now: resume)
        #expect(arc.upperBound + rotation == -30)
    }

    @Test("Running arcs show only the next hour while retaining the session start as angle zero")
    func rollingMeetingHorizon() {
        let now = start.addingTimeInterval(20 * 60)
        let meetings = [meeting("finished", 5, 19), meeting("current", 15, 25), meeting("future", 75, 90)]
        let arcs = FocusDial.meetingArcs(start: start, now: now, busyEvents: meetings)
        let rotation = FocusDial.meetingRotation(sessionStart: start, now: now)
        #expect(arcs.map { ($0.lowerBound + rotation)...($0.upperBound + rotation) } == [-30...0, -360 ... -330])
    }

    @Test("Near the end, the running dial excludes meetings after the exact remaining duration")
    func runningInfoUsesExactTime() {
        let events = [meeting("Standup", 0.75, 15)]
        #expect(FocusDial.runningInfo(now: start, remainingSeconds: 30, busyEvents: events).isEmpty)
        #expect(FocusDial.runningInfo(now: start, remainingSeconds: 60, busyEvents: events) == "Standup in 1 minute")
        #expect(FocusDial.runningInfo(now: start, remainingSeconds: -1, busyEvents: events) == "Overrun")
    }

    @Test("Dial uses total minutes and asymmetric second rounding")
    func formatsTime() {
        #expect(FocusDial.Face(remainingSeconds: 3600).timeText == "60:00")
        #expect(FocusDial.Face(remainingSeconds: 0.4).timeText == "00:01")
        #expect(FocusDial.Face(remainingSeconds: -65.4).timeText == "01:05")
    }

    private func meeting(_ title: String, _ from: Double, _ to: Double) -> CalendarEvent {
        CalendarEvent(
            id: title,
            title: title,
            startDate: start.addingTimeInterval(from * 60),
            endDate: start.addingTimeInterval(to * 60),
            calendarID: "work",
            calendarTitle: "Work",
            accountName: "Work",
            sourceKind: .apple
        )
    }
}
