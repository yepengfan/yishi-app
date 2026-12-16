import Foundation
import Testing
@testable import YishiCore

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
    }

    private static func project(_ world: YishiBDDWorld, day: Date) -> ScheduleDay {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return ScheduleDay(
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
