import Foundation
import Testing
@testable import YishiCore

/// A session that crosses midnight is one completion, on the day it ends.
@Suite("Schedule day across midnight")
struct ScheduleDayMidnightTests {
    private let task = UUID()

    /// Projects the day on each side of the midnight that starts `year-month-day`.
    private struct Night {
        let midnight: Date
        let calendar: Calendar

        init(_ year: Int, _ month: Int, _ day: Int, zone: String = "UTC") throws {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try #require(TimeZone(identifier: zone))
            let noon = try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
            midnight = calendar.startOfDay(for: noon)
            self.calendar = calendar
        }

        func date(_ minutes: Double) -> Date { midnight.addingTimeInterval(minutes * 60) }

        func days(
            _ sessions: [FocusSession], active: ActiveSessionContext? = nil, now: Date? = nil
        ) -> (before: ScheduleDay, after: ScheduleDay) {
            func project(_ day: Date) -> ScheduleDay {
                ScheduleDay(
                    day: day, now: now ?? date(600), calendar: calendar, events: [], sessions: sessions, activeSession: active
                )
            }
            return (project(date(-1)), project(midnight))
        }
    }

    private func session(
        _ night: Night, from start: Double, to end: Double, active: Double? = nil, planned: Double = 25,
        outcome: SessionOutcome = .completed
    ) -> FocusSession {
        FocusSession(
            taskID: task, taskTitle: "Draft", startedAt: night.date(start), endedAt: night.date(end),
            plannedSeconds: planned * 60, actualSeconds: (active ?? end - start) * 60, outcome: outcome
        )
    }

    private func kinds(_ day: ScheduleDay) -> [EffortPip.Kind] { day.tasks.flatMap(\.pips).map(\.kind) }

    @Test func aCompletedSessionCountsOnceOnTheDayItEnds() throws {
        let night = try Night(2025, 12, 9)
        let days = night.days([session(night, from: -10, to: 15)])
        #expect(kinds(days.before) == [.partial(actualSeconds: 600)])
        #expect(kinds(days.after) == [.completed])
        #expect(days.before.completedPomodoros == 0)
        #expect(days.after.completedPomodoros == 1)
        #expect(days.before.spentSeconds == 600)
        #expect(days.after.spentSeconds == 900)
        #expect(days.before.tasks.first?.pips.first?.partialFillFraction == 0.4)
    }

    @Test func pausedTimeIsSharedBeforeThePartialDotFills() throws {
        let night = try Night(2025, 12, 9)
        let days = night.days([session(night, from: -20, to: 30, active: 25)])
        #expect(kinds(days.before) == [.partial(actualSeconds: 600)])
        #expect(kinds(days.after) == [.completed])
    }

    @Test func aSessionEndingAtMidnightBelongsToTheDayBefore() throws {
        let night = try Night(2025, 12, 9)
        let days = night.days([session(night, from: -25, to: 0)])
        #expect(kinds(days.before) == [.completed])
        #expect(days.before.completedPomodoros == 1)
        #expect(days.after.focus.isEmpty)
        #expect(days.after.completedPomodoros == 0)
    }

    @Test func anEarlyStopIsPartialOnBothDays() throws {
        let night = try Night(2025, 12, 9)
        let days = night.days([session(night, from: -10, to: 5, outcome: .interrupted)])
        #expect(kinds(days.before) == [.partial(actualSeconds: 600)])
        #expect(kinds(days.after) == [.partial(actualSeconds: 300)])
        #expect(days.before.completedPomodoros + days.after.completedPomodoros == 0)
    }

    @Test(arguments: [-40.0, -10]) func overtimeStillSplitsByDay(start: Double) throws {
        let night = try Night(2025, 12, 9)
        let days = night.days([session(night, from: start, to: 35)])
        #expect(kinds(days.before) == [.partial(actualSeconds: -start * 60)])
        #expect(kinds(days.after) == [.completed])
        #expect(days.before.spentSeconds == -start * 60)
        #expect(days.after.spentSeconds == 35 * 60)

        // The planned end can fall on either day. Only that side of midnight changes color.
        let plannedEnd = night.date(start + 25)
        #expect(days.before.focus.first?.overrunStart == plannedEnd)
        let before = try #require(FocusDayStrip(day: days.before, now: night.date(600), calendar: night.calendar)?.blocks.first)
        let after = try #require(FocusDayStrip(day: days.after, now: night.date(600), calendar: night.calendar)?.blocks.first)
        #expect((before.overrunStart != nil) == (plannedEnd < night.midnight))
        #expect(try #require(after.overrunStart) >= after.start)
        #expect((after.overrunStart == after.start) == (plannedEnd <= night.midnight))
    }

    @Test func aRunningSessionIsActiveOnlyOnTheCurrentDay() throws {
        let night = try Night(2025, 12, 9)
        let active = ActiveSessionContext(
            taskID: task, taskTitle: "Draft", startedAt: night.date(-10), plannedSeconds: 1_500, lastResumedAt: night.date(-10)
        )
        let days = night.days([], active: active, now: night.date(5))
        #expect(kinds(days.before) == [.partial(actualSeconds: 600)])
        #expect(kinds(days.after) == [.active])
        #expect(days.before.completedPomodoros + days.after.completedPomodoros == 0)
    }

    /// Los Angeles changes its clocks at 2:00, so one neighboring day is 23 or 25 hours long.
    /// Santiago changes them at midnight: a day starts at 1:00, or its last hour repeats.
    @Test(arguments: [
        ("America/Los_Angeles", 2025, 3, 9), ("America/Los_Angeles", 2025, 3, 10),
        ("America/Los_Angeles", 2025, 11, 2), ("America/Los_Angeles", 2025, 11, 3),
        ("America/Santiago", 2025, 9, 7), ("America/Santiago", 2025, 4, 6)
    ])
    func clockChangesKeepOneCompletion(zone: String, year: Int, month: Int, day: Int) throws {
        let night = try Night(year, month, day, zone: zone)
        let crossing = night.days([session(night, from: -10, to: 15)])
        #expect(kinds(crossing.before) == [.partial(actualSeconds: 600)])
        #expect(kinds(crossing.after) == [.completed])
        #expect(crossing.before.spentSeconds + crossing.after.spentSeconds == 1_500)

        let ending = night.days([session(night, from: -25, to: 0)])
        #expect(ending.before.completedPomodoros == 1)
        #expect(ending.after.focus.isEmpty)
    }

    @Test func twoDaysAddUpToEachSessionOnce() throws {
        let night = try Night(2025, 12, 9)
        let sessions = [
            session(night, from: -200, to: -175), session(night, from: -100, to: -90, outcome: .interrupted),
            session(night, from: -20, to: 20), session(night, from: 60, to: 85)
        ]
        let days = night.days(sessions)
        #expect(days.before.completedPomodoros == 1)
        #expect(days.after.completedPomodoros == 2)
        #expect(
            days.before.completedPomodoros + days.after.completedPomodoros == sessions.count { $0.outcome == .completed }
        )
        #expect(days.before.spentSeconds + days.after.spentSeconds == sessions.reduce(0) { $0 + $1.actualSeconds })
        for day in [days.before, days.after] {
            #expect(kinds(day).count { $0 == .completed } == day.completedPomodoros)
        }
    }
}
