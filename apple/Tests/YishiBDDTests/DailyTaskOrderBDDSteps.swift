import Foundation
import Testing
@testable import YishiCore

@MainActor
enum DailyTaskOrderBDDSteps {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let taskExample = "(?:I add )?a task \"([^\"]+)\" due (today|yesterday) estimated at ([0-9]+) minutes"
        try registry.register(taskExample) { world, captures in
            let minutes = try #require(Int(captures[2]))
            let offset = captures[1] == "today" ? 0 : -1
            let due = try #require(calendar.date(byAdding: .day, value: offset, to: world.clock.now().addingTimeInterval(3_600)))
            _ = try #require(world.engine.addTask(
                title: captures[0], deadline: due, userOverrideMinutes: minutes
            ))
        }
        try registry.register("I reorder the Today rows to \"([^\"]+)\"") { world, captures in
            let taskIDs = try captures[0].components(separatedBy: ", ").map { try world.task(titled: $0).id }
            #expect(world.engine.setTodayTaskOrder(taskIDs, calendar: calendar))
        }
        try registry.register("an undated task \"([^\"]+)\"") { world, captures in
            _ = try #require(world.engine.addTask(title: captures[0], deadline: nil))
        }
        try registry.register("I release \"([^\"]+)\" in the slot before \"([^\"]+)\"") { world, captures in
            let source = try world.task(titled: captures[0]).id
            let destination = try world.task(titled: captures[1]).id
            world.engine.moveTodayTasks([source], before: destination, calendar: calendar)
        }
        try registry.register("I release \"([^\"]+)\" at the end of Today") { world, captures in
            world.engine.moveTodayTasks([try world.task(titled: captures[0]).id], before: nil, calendar: calendar)
        }
        try registry.register("the undated tasks are \"([^\"]+)\"") { world, captures in
            let groups = PlanningTaskGroups(
                tasks: world.engine.rankedPlan().map(\.task), now: world.clock.now(), calendar: calendar, timeZone: .gmt
            )
            #expect(groups.undated.map(\.title) == captures[0].components(separatedBy: ", "))
        }
        try registry.register("I reopen the focus store") { world, _ in world.reloadEngineFromStore() }
        try registry.register("I restore today's automatic task order") { world, _ in
            world.engine.restoreAutomaticTodayTaskOrder(calendar: calendar)
        }
        try registry.register("today's task order is \"([^\"]+)\"") { world, captures in
            let groups = PlanningTaskGroups(
                tasks: world.engine.rankedPlan().map(\.task), now: world.clock.now(), calendar: calendar, timeZone: .gmt
            )
            #expect(groups.today.map(\.title) == captures[0].components(separatedBy: ", "))
        }
        try registry.register("the widget's Today group is \"([^\"]+)\"") { world, captures in
            let now = world.clock.now()
            let snapshot = world.engine.taskWidgetSnapshot().recalculated(at: now, calendar: calendar)
            #expect(snapshot.taskGroups(at: now, calendar: calendar).today.map(\.title)
                == captures[0].components(separatedBy: ", "))
        }
    }
}
