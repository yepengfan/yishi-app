import Foundation
import Testing
import YishiCore
@testable import YishiUI

@MainActor
enum MenuBarBDDSteps {
    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .gmt
        return value
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a menu with overdue, timed, all-day and later tasks") { world, _ in
            let now = world.clock.now()
            let today = calendar.startOfDay(for: now)
            let allDay = TaskItem.encodedAllDayDeadline(for: today, calendar: calendar)
            _ = world.engine.addTask(title: "All day", deadline: allDay, isDueAllDay: true)
            _ = world.engine.addTask(title: "Afternoon", deadline: today.addingTimeInterval(16 * 3600))
            _ = world.engine.addTask(title: "Morning", deadline: today.addingTimeInterval(9 * 3600), userOverrideMinutes: 12)
            _ = world.engine.addTask(title: "Overdue", deadline: today.addingTimeInterval(-3600))
            _ = world.engine.addTask(title: "Later", deadline: today.addingTimeInterval(48 * 3600))
            _ = world.engine.addTask(title: "Undated")
        }
        try registry.register("the menu lists \"([^\"]+)\" in order") { world, captures in
            let titles = world.engine.menuBarDueTasks(calendar: calendar).map(\.task.title)
            #expect(titles == captures[0].components(separatedBy: ", "))
        }
        try registry.register("I mark \"([^\"]+)\" complete in the menu") { world, captures in
            _ = world.engine.completeTask(try world.task(titled: captures[0]).id)
        }
        try registry.register("the menu has nothing due today") { world, _ in
            #expect(world.engine.menuBarDueTasks(calendar: calendar).isEmpty)
        }
        try registry.register("the next card shows \"([^\"]+)\"") { world, captures in
            #expect(world.engine.menuBarTaskSelection(calendar: calendar).next?.task.title == captures[0])
        }
        try registry.register("the next card shows no recommendation") { world, _ in
            #expect(world.engine.menuBarTaskSelection(calendar: calendar).next == nil)
        }
        try registry.register("the remaining menu rows are \"([^\"]*)\"") { world, captures in
            let titles = world.engine.menuBarTaskSelection(calendar: calendar).remaining.map(\.task.title)
            #expect(titles.joined(separator: ", ") == captures[0])
        }
        try registry.register("starting \"([^\"]+)\" in the menu requires confirmation") { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.startMenuBarTimer(for: task.id) == .requiresConfirmation)
        }
        try registry.register("I confirm starting \"([^\"]+)\" in the menu") { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.startMenuBarTimer(for: task.id, replacingActive: true) == .opened)
        }
        try registerNextCardTimeSteps(on: registry)
        try registerTimerSteps(on: registry)
    }

    private static func registerNextCardTimeSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the next card writes \"([^\"]+)\"") { world, captures in
            let evaluation = try #require(world.engine.menuBarTaskSelection(calendar: calendar).next?.evaluation)
            #expect(TaskEffortDots(started: world.engine.effortPips(for: evaluation.task)) == nil)
            let minutes = evaluation.estimate.activeEstimateMinutes
            #expect(PlanningFormatting.durationLabel(minutes: minutes) == captures[0])
        }
        try registry.register("the next card shows only the effort dots") { world, _ in
            let evaluation = try #require(world.engine.menuBarTaskSelection(calendar: calendar).next?.evaluation)
            #expect(TaskEffortDots(started: world.engine.effortPips(for: evaluation.task)) != nil)
        }
    }

    private static func registerTimerSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"the remaining menu rows follow Tasks Today without "([^"]+)""#) { world, captures in
            let engine = world.engine
            let now = world.clock.now()
            let groups = PlanningTaskGroups(
                tasks: engine.planningListOrder(for: engine.rankedPlan(at: now)), now: now,
                calendar: calendar, timeZone: calendar.timeZone
            )
            let omitted = try world.task(titled: captures[0])
            let expected = groups.today.filter { $0.id != omitted.id }.map(\.id)
            #expect(engine.menuBarTaskSelection(calendar: calendar).remaining.map(\.task.id) == expected)
        }
        try registry.register("I set the Tasks Today order to \"([^\"]+)\"") { world, captures in
            let ids = try captures[0].components(separatedBy: ", ").map { try world.task(titled: $0).id }
            #expect(world.engine.setTodayTaskOrder(ids, calendar: calendar))
        }
        try registry.register("the menu status item displays \"([^\"]+)\"") { world, captures in
            #expect(world.engine.menuBarCompactTimeText() == captures[0])
        }
        try registry.register("the menu status item hides the readout") { world, _ in
            #expect(world.engine.menuBarCompactTimeText() == nil)
        }
        try registry.register("I press Stop in the menu card") { world, _ in
            #expect(world.engine.stopFocusSession()?.outcome == .interrupted)
        }
        try registry.register("the menu task \"([^\"]+)\" shows a partial effort dot") { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.effortPips(for: task).contains { $0.kind == .partial(actualSeconds: 600) })
        }
    }
}
