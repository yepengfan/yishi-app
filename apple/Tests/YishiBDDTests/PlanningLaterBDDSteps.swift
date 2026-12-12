import Foundation
import Testing
@testable import YishiCore

@MainActor
enum PlanningLaterBDDSteps {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("Later should contain \"([^\"]+)\" only") { world, captures in
            #expect(groups(in: world).later.map(\.title) == [captures[0]])
        }
        try registry.register("Later should be empty") { world, _ in
            #expect(groups(in: world).later.isEmpty)
        }
        try registry.register("the main task list should contain \"([^\"]+)\" only") { world, captures in
            #expect(groups(in: world).main.map(\.title) == [captures[0]])
        }
        try registry.register("the planning clock reaches the next UTC midnight") { world, _ in
            let day = try #require(calendar.dateInterval(of: .day, for: world.clock.now()))
            world.clock.set(day.end)
        }
        try registry.register("I add a daily all-day task \"([^\"]+)\" due today") { world, captures in
            _ = try #require(world.engine.addTask(
                title: captures[0],
                deadline: TaskItem.encodedAllDayDeadline(for: world.clock.now(), calendar: calendar),
                isDueAllDay: true,
                repeatRule: TaskRepeatRule(.daily),
                calendar: calendar
            ))
        }
        try registry.register("I complete task \"([^\"]+)\" from the Tasks list") { world, captures in
            _ = world.engine.completeTask(try world.task(titled: captures[0]).id)
        }
        try registry.register("I use the task completion undo banner") { world, _ in
            _ = world.engine.undoTaskCompletion()
        }
    }

    private static func groups(in world: YishiBDDWorld) -> PlanningTaskGroups {
        PlanningTaskGroups(tasks: world.engine.tasks, now: world.clock.now(), calendar: calendar, timeZone: .gmt)
    }
}
