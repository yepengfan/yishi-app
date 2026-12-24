import Foundation
import Testing
@testable import YishiCore

@Suite("Day replay")
struct DayReplayTests {
    private let task = UUID()

    private func calendar(_ zone: String = "UTC") throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    private func start(_ calendar: Calendar, _ year: Int = 2026, _ month: Int = 12, _ day: Int = 20) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day)))
    }

    /// A recorded block. `minutes` counts from the start of the day and may be negative.
    private func session(
        _ day: Date, _ minutes: ClosedRange<Double>, planned: Double? = nil, title: String = "Draft",
        outcome: SessionOutcome = .completed
    ) -> FocusSession {
        let length = minutes.upperBound - minutes.lowerBound
        return FocusSession(
            taskID: task, taskTitle: title, startedAt: day.addingTimeInterval(minutes.lowerBound * 60),
            endedAt: day.addingTimeInterval(minutes.upperBound * 60), plannedSeconds: (planned ?? length) * 60,
            actualSeconds: length * 60, outcome: outcome
        )
    }

    private func event(
        _ day: Date, _ minutes: ClosedRange<Double>, title: String = "Review", free: Bool = false, allDay: Bool = false
    ) -> CalendarEvent {
        CalendarEvent(
            id: title, title: title, startDate: day.addingTimeInterval(minutes.lowerBound * 60),
            endDate: day.addingTimeInterval(minutes.upperBound * 60), isAllDay: allDay,
            availability: free ? .free : .busy, calendarID: "work", calendarTitle: "Work", accountName: "Apple",
            sourceKind: .apple
        )
    }

    private func replay(
        _ day: Date, _ calendar: Calendar, sessions: [FocusSession] = [], events: [CalendarEvent] = [],
        sleep: SleepSchedule = SleepSchedule()
    ) throws -> DayReplay {
        let schedule = ScheduleDay(
            day: day, now: day.addingTimeInterval(5 * 86_400), calendar: calendar, events: events,
            sessions: sessions, activeSession: nil
        )
        return try #require(DayReplay(day: schedule, sleep: sleep, calendar: calendar))
    }

    // MARK: - What each minute shows

    @Test func focusWinsOverMeetingsThenSleepThenRest() throws {
        let calendar = try calendar(), day = try start(calendar)
        let replay = try replay(
            day, calendar, sessions: [session(day, 870...895), session(day, 60...85)],
            events: [event(day, 840...900), event(day, 1410...1430, title: "Late call")]
        )
        #expect(replay.kind(at: 850) == .meeting)
        #expect(replay.kind(at: 880) == .focus)
        #expect(replay.kind(at: 897) == .meeting)
        #expect(replay.kind(at: 30) == .sleep)
        #expect(replay.kind(at: 70) == .focus)
        #expect(replay.kind(at: 1420) == .meeting)
        #expect(replay.kind(at: 1435) == .sleep)
        #expect(replay.kind(at: 600) == .rest)
        #expect(replay.kind(at: 1440) == .sleep)
    }

    @Test func overtimeStartsAtThePlannedEnd() throws {
        let calendar = try calendar(), day = try start(calendar)
        let replay = try replay(day, calendar, sessions: [session(day, 600...640, planned: 25)])
        #expect(replay.spans.filter { $0.kind.isFocus }.map(\.range) == [600..<625, 625..<640])
        #expect(replay.kind(at: 630) == .overtime)
        #expect(replay.span(at: 630).title == "Draft")
        #expect(replay.span(at: 630).record == 625..<640)
        #expect(replay.totals.focusCount == 1)
        #expect(replay.finishedFocusTimes == [625])
    }

    @Test func freeAndAllDayEventsAreNotMeetings() throws {
        let calendar = try calendar(), day = try start(calendar)
        let replay = try replay(day, calendar, events: [
            event(day, 600...660, title: "Free", free: true), event(day, 0...1440, title: "Holiday", allDay: true),
        ])
        #expect(!replay.spans.contains { $0.kind == .meeting })
        #expect(replay.totals.meetingSeconds == 0)
    }

    @Test func aMeetingLabelKeepsItsWholeRangeUnderFocus() throws {
        let calendar = try calendar(), day = try start(calendar)
        let replay = try replay(day, calendar, sessions: [session(day, 870...895)], events: [event(day, 840...900)])
        #expect(replay.span(at: 845).record == 840..<900)
        #expect(replay.totals.meetingSeconds == 35 * 60)
    }

    @Test func aDayWithoutRecordsHasSleepAndRest() throws {
        let calendar = try calendar()
        let replay = try replay(try start(calendar), calendar)
        #expect(replay.spans.map(\.kind) == [.sleep, .rest, .sleep])
        #expect(replay.totals == DayReplay.Totals(focusSeconds: 0, focusCount: 0, meetingSeconds: 0, sleepSeconds: 8 * 3_600))
    }

    @Test func spansCoverTheDayWithoutGapsOrOverlaps() throws {
        let calendar = try calendar(), day = try start(calendar)
        let replay = try replay(
            day, calendar, sessions: [session(day, 600...640, planned: 25), session(day, 630...650), session(day, 650...651)],
            events: [event(day, 590...700), event(day, 620...720, title: "Second")]
        )
        #expect(replay.spans.first?.range.lowerBound == 0)
        #expect(replay.spans.last?.range.upperBound == 1440)
        for (previous, next) in zip(replay.spans, replay.spans.dropFirst()) {
            #expect(previous.range.upperBound == next.range.lowerBound)
        }
        #expect(replay.spans.allSatisfy { !$0.range.isEmpty })
    }

    // MARK: - Short gaps

    @Test func thePersonStaysAtTheDeskThroughAShortGapButTheBarDoesNot() throws {
        let calendar = try calendar(), day = try start(calendar)
        let replay = try replay(day, calendar, sessions: [
            session(day, 600...625), session(day, 639...664), session(day, 679...704),
        ])
        #expect(replay.kind(at: 630) == .rest)
        #expect(replay.sceneKind(at: 630) == .focus)
        // 15 minutes is no longer a short gap.
        #expect(replay.sceneKind(at: 670) == .rest)
    }

    @Test func aShortGapInsideSleepAlsoKeepsThePersonAtTheDesk() throws {
        let calendar = try calendar(), day = try start(calendar)
        let replay = try replay(day, calendar, sessions: [session(day, 60...85), session(day, 90...115)])
        #expect(replay.kind(at: 87) == .sleep)
        #expect(replay.sceneKind(at: 87) == .focus)
        #expect(replay.sceneKind(at: 120) == .sleep)
    }

    @Test func overtimeDoesNotContinueIntoAShortGap() throws {
        let calendar = try calendar(), day = try start(calendar)
        let replay = try replay(day, calendar, sessions: [session(day, 600...640, planned: 25), session(day, 645...670)])
        #expect(replay.sceneKind(at: 642) == .focus)
    }

    // MARK: - Midnight

    @Test func eachDayGetsItsOwnPartOfASessionAcrossMidnight() throws {
        let calendar = try calendar(), day = try start(calendar)
        let overnight = session(day, -20...30, planned: 40)
        let first = try replay(day.addingTimeInterval(-3_600), calendar, sessions: [overnight])
        let second = try replay(day, calendar, sessions: [overnight])
        #expect(first.spans.filter { $0.kind.isFocus }.map(\.range) == [1420..<1440])
        #expect(second.spans.filter { $0.kind.isFocus }.map(\.range) == [0..<20, 20..<30])
        #expect(first.totals.focusSeconds == 20 * 60)
        #expect(second.totals.focusSeconds == 30 * 60)
    }

    @Test(arguments: [(end: 30.0, first: 0, second: 1), (end: 0.0, first: 1, second: 0)])
    func aSessionAcrossMidnightCountsOnTheDayItEnds(end: Double, first: Int, second: Int) throws {
        let calendar = try calendar(), day = try start(calendar)
        let overnight = session(day, -25...end)
        let before = try replay(day.addingTimeInterval(-3_600), calendar, sessions: [overnight])
        let after = try replay(day, calendar, sessions: [overnight])
        #expect(before.totals.focusCount == first)
        #expect(before.finishedFocusTimes.count == first)
        #expect(after.totals.focusCount == second)
        #expect(after.finishedFocusTimes.count == second)
    }

    /// The replay counts focus sessions exactly as the Schedule page and the Today widget do.
    @Test(arguments: [
        [-25.0...30], [-25.0...0], [600.0...625], [600.0...640], [-40.0...30, 600...625, 700...725]
    ])
    func theFocusCountIsTheScheduleDaysCount(minutes: [ClosedRange<Double>]) throws {
        let calendar = try calendar(), day = try start(calendar)
        let sessions = minutes.map { session(day, $0, planned: 25) }
            + [session(day, 800...812, planned: 25, outcome: .interrupted)]
        for date in [day.addingTimeInterval(-3_600), day] {
            let schedule = ScheduleDay(
                day: date, now: day.addingTimeInterval(5 * 86_400), calendar: calendar, events: [],
                sessions: sessions, activeSession: nil
            )
            let replay = try #require(DayReplay(day: schedule, sleep: SleepSchedule(), calendar: calendar))
            #expect(replay.totals.focusCount == schedule.completedPomodoros)
            #expect(replay.finishedFocusTimes.count == schedule.completedPomodoros)
        }
    }

    @Test func overtimeThatBeganYesterdayFinishesItsTomatoAtMidnight() throws {
        let calendar = try calendar(), day = try start(calendar)
        let replay = try replay(day, calendar, sessions: [session(day, -40...30, planned: 25)])
        #expect(replay.spans.first?.kind == .overtime)
        #expect(replay.finishedFocusTimes == [0])
    }

    @Test func anEarlyStopIsTimeButNotAFinishedSession() throws {
        let calendar = try calendar(), day = try start(calendar)
        let replay = try replay(day, calendar, sessions: [session(day, 600...612, planned: 25, outcome: .interrupted)])
        #expect(replay.totals.focusSeconds == 12 * 60)
        #expect(replay.totals.focusCount == 0)
        #expect(replay.finishedFocusTimes.isEmpty)
    }

    // MARK: - Daylight saving

    @Test func daylightSavingDaysUseTheirRealLength() throws {
        let calendar = try calendar("America/Los_Angeles")
        let spring = try replay(try start(calendar, 2026, 3, 8), calendar)
        let autumn = try replay(try start(calendar, 2026, 11, 1), calendar)
        #expect(spring.length == 23 * 60)
        #expect(autumn.length == 25 * 60)
        #expect(spring.hour(at: 60) == 1)
        #expect(spring.hour(at: 120) == 3)
        #expect(spring.hour(at: 12 * 60) == 13)
        #expect(autumn.hour(at: 60) == 1)
        #expect(autumn.hour(at: 120) == 1)
        #expect(autumn.hour(at: 12.5 * 60) == 11.5)
        #expect(spring.hour(at: spring.length) == 24)
        #expect(autumn.hour(at: autumn.length) == 24)
        #expect(spring.ticks == [0, 5, 11, 17, 23].map { $0 * 60 })
        #expect(autumn.ticks == [0, 7, 13, 19, 25].map { $0 * 60 })
    }

    @Test func dateMatchesTheElapsedMinute() throws {
        let calendar = try calendar(), day = try start(calendar)
        #expect(try replay(day, calendar).date(at: 510.5) == day.addingTimeInterval(510.5 * 60))
    }

    // MARK: - Walking

    @Test func thePersonIsAtTheDeskForEveryRecordedMinute() throws {
        let calendar = try calendar(), day = try start(calendar)
        let replay = try replay(
            day, calendar, sessions: [session(day, 60...85), session(day, 510...535), session(day, 545...590, planned: 25)],
            events: [event(day, 840...900)]
        )
        let journey = DayReplayJourney(replay)
        for minute in stride(from: 0.0, to: replay.length, by: 0.5) where replay.kind(at: minute).isAtDesk {
            #expect(journey.position(at: minute).station == 4, "at \(minute)")
        }
        #expect(journey.position(at: 1_439).station == 0)
        #expect(journey.position(at: 1_200).station == 1)
    }

    @Test func lightEasesAcrossABoundary() throws {
        let calendar = try calendar(), day = try start(calendar)
        let journey = DayReplayJourney(try replay(day, calendar, events: [event(day, 600...660)]))
        #expect(journey.amount(of: [.meeting], at: 630) == 1)
        #expect(journey.amount(of: [.meeting], at: 500) == 0)
        #expect((0.3...0.7).contains(journey.amount(of: [.meeting], at: 600)))
    }

    // MARK: - Which days can be replayed

    @Test func onlyAnEndedDayCanBeReplayed() throws {
        let calendar = try calendar("America/Los_Angeles")
        let midnight = try start(calendar, 2026, 12, 20)
        let now = midnight.addingTimeInterval(-1)
        var selection = ScheduleDaySelection()
        #expect(selection.endedDay(at: now, calendar: calendar) == nil)
        selection.step(-1, now: now, calendar: calendar)
        #expect(selection.endedDay(at: now, calendar: calendar)?.end == midnight.addingTimeInterval(-86_400))
        selection.select(midnight, now: now, calendar: calendar)
        #expect(selection.endedDay(at: now, calendar: calendar) == nil)
        // The chosen day becomes today at midnight, and can be replayed one midnight later.
        #expect(selection.endedDay(at: midnight, calendar: calendar) == nil)
        #expect(selection.endedDay(at: midnight.addingTimeInterval(86_399), calendar: calendar) == nil)
        #expect(selection.endedDay(at: midnight.addingTimeInterval(86_400), calendar: calendar)?.start == midnight)
    }

    @Test func followingTodayNeverOffersAReplayAfterMidnight() throws {
        let calendar = try calendar(), midnight = try start(calendar)
        let selection = ScheduleDaySelection()
        #expect(selection.endedDay(at: midnight.addingTimeInterval(-1), calendar: calendar) == nil)
        #expect(selection.endedDay(at: midnight, calendar: calendar) == nil)
    }
}

@MainActor
@Suite("Day replay clock")
struct DayReplayClockTests {
    private let start = Date(timeIntervalSince1970: 0)

    @Test(arguments: [1_380.0, 1_440, 1_500])
    func oneSecondIsOneHour(length: Double) {
        let clock = DayReplayClock(length: length)
        clock.play(at: start)
        #expect(clock.minute(at: start.addingTimeInterval(6)) == 360)
        #expect(clock.remainingTime(at: start) == length / 60)
        #expect(!clock.isFinished(at: start.addingTimeInterval(length / 60 - 0.01)))
        #expect(clock.isFinished(at: start.addingTimeInterval(length / 60)))
    }

    @Test func stepsMoveOneHourAndStayInsideTheDay() {
        let clock = DayReplayClock(length: 1_440)
        clock.step(hours: -1, at: start)
        #expect(clock.minute(at: start) == 0)
        clock.seek(to: 630, at: start)
        clock.step(hours: 1, at: start)
        #expect(clock.minute(at: start) == 690)
        clock.seek(to: 1_430, at: start)
        clock.step(hours: 1, at: start)
        #expect(clock.isFinished(at: start))
        clock.step(hours: -1, at: start)
        #expect(clock.minute(at: start) == 1_380)
    }

    @Test func playbackStopsAtTheEndAndPlaysAgainFromTheStart() {
        let clock = DayReplayClock(length: 1_440)
        clock.play(at: start)
        clock.pause(at: start.addingTimeInterval(7))
        #expect(clock.minute(at: start.addingTimeInterval(100)) == 420)
        clock.play(at: start.addingTimeInterval(100))
        clock.settle(at: start.addingTimeInterval(200))
        #expect(!clock.isPlaying)
        #expect(clock.isFinished(at: start.addingTimeInterval(200)))
        clock.toggle(at: start.addingTimeInterval(201))
        #expect(clock.isPlaying)
        #expect(clock.minute(at: start.addingTimeInterval(201)) == 0)
    }

    @Test func seekingWhilePlayingKeepsPlaying() {
        let clock = DayReplayClock(length: 1_440)
        clock.play(at: start)
        clock.seek(to: 600, at: start.addingTimeInterval(2))
        #expect(clock.minute(at: start.addingTimeInterval(3)) == 660)
        clock.seek(to: 1_440, at: start.addingTimeInterval(3))
        #expect(!clock.isPlaying)
    }

    @Test func thereIsNoEndWhilePaused() {
        let clock = DayReplayClock(length: 1_440)
        #expect(clock.endDate == nil)
        clock.seek(to: 600, at: start)
        #expect(clock.endDate == nil)
        clock.play(at: start)
        clock.pause(at: start.addingTimeInterval(2))
        #expect(clock.endDate == nil)
    }

    /// The page waits for the end of the day, so every move of the playhead has to move the end too.
    @Test func theEndMovesWithEveryMoveOfThePlayhead() {
        let clock = DayReplayClock(length: 1_440)
        clock.seek(to: 1_200, at: start)
        clock.play(at: start)
        #expect(clock.endDate == start.addingTimeInterval(4))
        clock.step(hours: -1, at: start.addingTimeInterval(1))
        #expect(clock.endDate == start.addingTimeInterval(5))
        clock.step(hours: 2, at: start.addingTimeInterval(2))
        #expect(clock.endDate == start.addingTimeInterval(3))
        clock.seek(to: 0, at: start.addingTimeInterval(3))
        #expect(clock.endDate == start.addingTimeInterval(27))
    }

    @Test func playingAgainSetsANewEnd() {
        let clock = DayReplayClock(length: 1_440)
        clock.seek(to: 1_380, at: start)
        clock.play(at: start)
        #expect(clock.endDate == start.addingTimeInterval(1))
        // The day has ended, but nothing has settled the transport yet: Play Again starts a new day from here.
        clock.toggle(at: start.addingTimeInterval(3))
        #expect(clock.isPlaying)
        #expect(clock.endDate == start.addingTimeInterval(27))
    }
}
