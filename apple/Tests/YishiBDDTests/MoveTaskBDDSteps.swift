import Foundation
import Testing
@testable import YishiCore

@MainActor
enum MoveTaskBDDSteps {
    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .gmt
        return value
    }

    /// "2026-12-16" is a whole day, "2026-12-16 15:00" a time.
    private static func date(_ text: String) throws -> Date {
        let day = Date.ISO8601FormatStyle().year().month().day()
        return try (text.count > 10 ? day.dateTimeSeparator(.space).time(includingFractionalSeconds: false) : day)
            .parse(text.count > 10 ? text + ":00" : text)
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(
            "it is noon on 2026-12-16 and a (weekly )?task (?:due \"([^\"]+)\"|without a date)"
        ) { world, captures in
            let due = captures[1]
            world.clock.set(try date("2026-12-16 12:00"))
            world.engine.deviceCalendar = { calendar }
            let task = world.engine.addTask(
                title: "Report", deadline: due.isEmpty ? nil : try date(due), isDueAllDay: due.count == 10,
                repeatRule: captures[0].isEmpty ? nil : TaskRepeatRule(.weekly), calendar: calendar
            )
            world.originalRecurringTaskID = try #require(task?.id)
        }
        try registry.register("the timer of the task runs") { world, _ in
            world.engine.launchFocus(on: try #require(world.originalRecurringTaskID))
        }
        try registry.register("I move the task to (tomorrow|today) from its row") { world, captures in
            let day: TaskMoveDay = captures[0] == "today" ? .today : .tomorrow
            world.engine.moveTask(try #require(world.originalRecurringTaskID), to: day, calendar: calendar)
        }
        try registry.register("I delete the task from its row") { world, _ in
            world.engine.deleteTaskOccurrence(try #require(world.originalRecurringTaskID))
        }
        try registry.register("I undo the move after (\\d+) seconds") { world, captures in
            world.clock.advance(by: try #require(TimeInterval(captures[0])))
            world.engine.undoTaskMove()
        }
        try registry.register("I undo the deletion from the row") { world, _ in
            world.engine.undoDeletion()
        }
        try registry.register("I complete the moved task") { world, _ in
            world.engine.completeTask(try #require(world.originalRecurringTaskID))
        }
        try registry.register("the task is in (Today|Later), due \"([^\"]+)\"") { world, captures in
            let groups = world.engine.planningTaskGroups(
                for: world.engine.rankedPlan(), at: world.engine.currentDate, calendar: calendar
            )
            let task = try #require((captures[0] == "Today" ? groups.today : groups.later).first)
            #expect(world.engine.incompleteTasks.map(\.id) == [world.originalRecurringTaskID])
            #expect(task.deadline == (try date(captures[1])))
            #expect(task.isDueAllDay == (captures[1].count == 10))
        }
        try registry.register("the next occurrence is due \"([^\"]+)\"") { world, captures in
            let next = try #require(world.engine.incompleteTasks.first)
            #expect(world.engine.incompleteTasks.count == 1)
            #expect(next.id != world.originalRecurringTaskID)
            #expect(next.deadline == (try date(captures[0])))
        }
    }
}
