import Foundation
import Testing
@testable import YishiCore
@testable import YishiUI

@MainActor
enum ScheduleBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a Schedule day with an overrun session and a running timer") { world, _ in
            let task = try #require(world.engine.addTask(title: "Review"))
            let now = world.clock.now()
            world.recordedSessions = [
                FocusSession(
                    taskID: task.id, taskTitle: task.title, startedAt: now.addingTimeInterval(-3600),
                    endedAt: now.addingTimeInterval(-1500), plannedSeconds: 1500, actualSeconds: 2100,
                    outcome: .completed
                )
            ]
            _ = world.engine.openTimer(for: .task(task.id))
            world.engine.startFocus()
            world.clock.advance(by: 600)
        }
        try registry.register("Timed includes 45 minutes of focus") { world, _ in
            let day = project(world, day: world.clock.now())
            #expect(day.spentSeconds == 2700)
        }
        try registry.register("the day shows an overrun block and a running block") { world, _ in
            let day = project(world, day: world.clock.now())
            #expect(day.focus.map(\.status) == [.overrun, .running])
        }
        try registry.register("tomorrow has a 30-minute busy appointment and a free appointment") { world, _ in
            let start = world.clock.now().addingTimeInterval(86400)
            world.calendarEvents = [event("Busy", start: start, availability: .busy),
                                    event("Free", start: start.addingTimeInterval(1800), availability: .free)]
        }
        try registry.register("tomorrow shows both events with 30 scheduled minutes and no focus") { world, _ in
            let day = project(world, day: world.clock.now().addingTimeInterval(86400))
            #expect(day.events.count == 2)
            #expect(day.scheduledSeconds == 1800)
            #expect(day.focus.isEmpty)
        }
        try registerMidnightSteps(on: registry)
        try registerPausedStop(on: registry)
        try registerDaySelection(on: registry)
    }

    private static func registerMidnightSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a completed 25-minute session that started 10 minutes before midnight") { world, _ in
            let midnight = calendar.startOfDay(for: world.clock.now())
            world.recordedSessions = [
                FocusSession(
                    taskID: UUID(), taskTitle: "Review", startedAt: midnight.addingTimeInterval(-600),
                    endedAt: midnight.addingTimeInterval(900), plannedSeconds: 1500, actualSeconds: 1500, outcome: .completed
                )
            ]
        }
        try registry.register("the day it started shows 10 minutes and a partial dot") { world, _ in
            let day = project(world, day: calendar.startOfDay(for: world.clock.now()).addingTimeInterval(-60))
            #expect(day.spentSeconds == 600)
            #expect(day.tasks.flatMap(\.pips).map(\.kind) == [.partial(actualSeconds: 600)])
        }
        try registry.register("the day it ended shows 15 minutes and a completed dot") { world, _ in
            let day = project(world, day: world.clock.now())
            #expect(day.spentSeconds == 900)
            #expect(day.tasks.flatMap(\.pips).map(\.kind) == [.completed])
        }
    }

    private static func registerPausedStop(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I focus for 20 minutes late in the evening and pause") { world, _ in
            let midnight = calendar.startOfDay(for: world.clock.now()).addingTimeInterval(86_400)
            world.clock.set(midnight.addingTimeInterval(-7200))
            world.engine.launchFocus(on: try #require(world.engine.addTask(title: "Review")).id)
            world.clock.advance(by: 1200)
            world.engine.pauseFocus()
        }
        try registry.register("I stop the timer the next morning") { world, _ in
            world.clock.advance(by: 11 * 3600)
            world.engine.stopFocusSession()
            world.recordedSessions = world.engine.sessions
        }
        try registry.register("the evening shows one 20-minute block with 20 minutes of focus") { world, _ in
            let day = project(world, day: world.clock.now().addingTimeInterval(-86_400))
            #expect(day.focus.map(\.interval.duration) == [1200])
            #expect(day.spentSeconds == 1200)
        }
        try registry.register("the next day shows no focus") { world, _ in
            #expect(project(world, day: world.clock.now()).focus.isEmpty)
        }
    }

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private static func registerDaySelection(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I choose December 31 in the Schedule date picker") { world, _ in
            let date = try #require(calendar.date(from: DateComponents(year: 2025, month: 12, day: 31)))
            world.priorScheduleSelection = world.scheduleSelection
            world.scheduleSelection.select(date, now: world.clock.now(), calendar: calendar)
        }
        try registry.register("Schedule displays December 31") { world, _ in
            let day = world.scheduleSelection.day(at: world.clock.now(), calendar: calendar)
            let expected = try #require(calendar.date(from: DateComponents(year: 2025, month: 12, day: 31)))
            #expect(day == expected)
        }
        try registry.register("I move Schedule to the next day") { world, _ in
            world.priorScheduleSelection = world.scheduleSelection
            world.scheduleSelection.step(1, now: world.clock.now(), calendar: calendar)
        }
        try registry.register("Schedule displays January 1") { world, _ in
            let day = world.scheduleSelection.day(at: world.clock.now(), calendar: calendar)
            let expected = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)))
            #expect(day == expected)
        }
        try registry.register("I move Schedule to the previous day") { world, _ in
            world.priorScheduleSelection = world.scheduleSelection
            world.scheduleSelection.step(-1, now: world.clock.now(), calendar: calendar)
        }
        try registry.register("I return Schedule to today") { world, _ in
            world.priorScheduleSelection = world.scheduleSelection
            world.scheduleSelection.returnToToday()
        }
        try registry.register("Schedule displays today") { world, _ in
            let now = world.clock.now()
            #expect(world.scheduleSelection.day(at: now, calendar: calendar) == calendar.startOfDay(for: now))
        }
        try registry.register("the timeline keeps the hours on screen") { world, _ in
            #expect(world.scheduleSelection.nowRequests == world.priorScheduleSelection.nowRequests)
        }
        try registry.register("the timeline shows the hours around now") { world, _ in
            #expect(world.scheduleSelection.nowRequests == world.priorScheduleSelection.nowRequests + 1)
            let now = world.clock.now()
            let day = try #require(calendar.dateInterval(of: .day, for: now))
            let pointsPerHour: CGFloat = 96
            let viewport: CGFloat = 480
            let top = CGFloat(ScheduleTimelineView.landingHour(
                near: now, in: day, viewportHeight: viewport, pointsPerHour: pointsPerHour
            )) * pointsPerHour
            let nowY = CGFloat(now.timeIntervalSince(day.start) / 3600) * pointsPerHour
            #expect((top...(top + viewport)).contains(nowY))
        }
        try registry.register("I choose Schedule again") { world, _ in
            world.priorScheduleSelection = world.scheduleSelection
            chooseSchedule(in: world, whileShowing: true)
        }
        try registry.register("I open Schedule from another page") { world, _ in
            world.priorScheduleSelection = world.scheduleSelection
            chooseSchedule(in: world, whileShowing: false)
        }
        try registry.register("I open the replay of yesterday from Schedule") { world, _ in
            world.scheduleSelection.step(-1, now: world.clock.now(), calendar: calendar)
            world.scheduleReplayOpen = true
        }
        try registry.register("the replay is closed") { world, _ in
            #expect(!world.scheduleReplayOpen)
        }
        try registry.register("Schedule displays tomorrow") { world, _ in
            let now = world.clock.now()
            let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)))
            #expect(world.scheduleSelection.day(at: now, calendar: calendar) == tomorrow)
        }
    }

    /// The Schedule tab on iPhone and iPad and the Schedule sidebar row on Mac make this choice.
    private static func chooseSchedule(in world: YishiBDDWorld, whileShowing: Bool) {
        let state = ScheduleScreenState(calendarController: nil)
        state.daySelection = world.scheduleSelection
        let shown = world.scheduleSelection.day(at: world.clock.now(), calendar: calendar)
        if world.scheduleReplayOpen, let day = calendar.dateInterval(of: .day, for: shown) {
            state.replayedDay = ReplayedDay(interval: day, calendar: calendar)
        }
        state.chooseSchedule(whileShowing: whileShowing)
        world.scheduleSelection = state.daySelection
        world.scheduleReplayOpen = state.replayedDay != nil
    }

    private static func project(_ world: YishiBDDWorld, day: Date) -> ScheduleDay {
        ScheduleDay(
            day: day, now: world.clock.now(), calendar: calendar, events: world.calendarEvents,
            sessions: world.recordedSessions, activeSession: world.engine.activeSession
        )
    }

    private static func event(_ title: String, start: Date, availability: CalendarAvailability) -> CalendarEvent {
        CalendarEvent(
            id: title, title: title, startDate: start, endDate: start.addingTimeInterval(1800), isAllDay: false,
            availability: availability, participationStatus: .accepted, calendarID: "calendar",
            calendarTitle: "Work", accountName: "Apple", sourceKind: .apple
        )
    }
}
