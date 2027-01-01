import Foundation
import Testing
@testable import YishiCore
@testable import YishiUI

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
        try registry.register("the list of Tasks has (a|no) header") { world, captures in
            let plan = world.engine.rankedPlan(at: world.clock.now())
            let visible = PlanningVisibleTaskGroups(groups(in: world), evaluations: plan)
            #expect(visible.hasHeader == (captures[0] == "a"))
        }
        try registerPageSteps(on: registry)
    }

    private static func registerPageSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#""([^"]+)" is due on (\d{4}-\d\d-\d\d)(?: (\d\d):(\d\d))?"#) { world, captures in
            let day = try Date(captures[1], strategy: .iso8601.year().month().day())
            let minutes = Double(captures[2]).map { $0 * 60 + (Double(captures[3]) ?? 0) }
            _ = try #require(world.engine.addTask(
                title: captures[0], deadline: day.addingTimeInterval((minutes ?? 0) * 60), isDueAllDay: minutes == nil,
                calendar: calendar
            ))
        }
        try registry.register(#"the Later days read "([^"]+)" in "([^"]+)""#) { world, captures in
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .gmt
            calendar.locale = Locale(identifier: captures[1])
            let titles = days(in: world).map {
                PlanningFormatting.dayTitle($0.day, relativeTo: world.clock.now(), calendar: calendar)
            }
            #expect(titles.joined(separator: "; ") == captures[0])
        }
        try registry.register(#"the Later page lists "([^"]*)""#) { world, captures in
            #expect(days(in: world).flatMap(\.tasks).map(\.task.title).joined(separator: "; ") == captures[0])
        }
        try registry.register(#"I search the Later page for "([^"]+)""#) { world, captures in
            world.laterSearch = captures[0]
        }
        try registry.register(#"I (complete|move to today|delete) "([^"]+)" on the Later page"#) { world, captures in
            let id = try world.task(titled: captures[1]).id
            switch captures[0] {
            case "complete": world.engine.completeTask(id)
            case "delete": world.engine.deleteTaskOccurrence(id)
            default: world.engine.moveTask(id, to: .today, calendar: calendar)
            }
        }
    }

    private static func days(in world: YishiBDDWorld) -> [TaskDay<PlannedTaskEvaluation>] {
        world.engine.laterTaskDays(matching: world.laterSearch, at: world.clock.now(), calendar: calendar)
    }

    private static func groups(in world: YishiBDDWorld) -> PlanningTaskGroups {
        PlanningTaskGroups(tasks: world.engine.tasks, now: world.clock.now(), calendar: calendar, timeZone: .gmt)
    }
}
