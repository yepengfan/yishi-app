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
        try registry.register("(?:I add )?a task \"([^\"]+)\" due today estimated at ([0-9]+) minutes") { world, captures in
            let minutes = try #require(Int(captures[1]))
            _ = try #require(world.engine.addTask(
                title: captures[0], deadline: world.clock.now(), userOverrideMinutes: minutes
            ))
        }
        try registry.register("I set today's task order to \"([^\"]+)\"") { world, captures in
            let taskIDs = try captures[0].components(separatedBy: ", ").map { try world.task(titled: $0).id }
            #expect(world.engine.setTodayTaskOrder(taskIDs, calendar: calendar))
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
    }
}
