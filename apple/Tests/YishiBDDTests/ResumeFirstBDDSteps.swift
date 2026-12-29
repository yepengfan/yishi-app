import Foundation
import Testing
@testable import YishiCore

@MainActor
enum ResumeFirstBDDSteps {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a resume workspace (with a calm task due today|without due dates)") { world, captures in
            let morning = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 9)))
            world.clock.set(morning)
            let due = captures[0] == "without due dates" ? nil : morning.addingTimeInterval(14 * 3_600)
            world.engine.addTask(title: "Primary", importanceScore: 0.9, deadline: due, userOverrideMinutes: 10)
            world.engine.addTask(title: "Continue", importanceScore: 0.2, userOverrideMinutes: 20)
            world.engine.settings = FocusSettings(focusMinutes: 5, breakMinutes: 5)
        }
        try registry.register("a resume workspace with three urgent tasks due today") { world, _ in
            let morning = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 7)))
            world.clock.set(morning)
            let due = morning.addingTimeInterval(11 * 3_600)
            for (title, minutes) in [("Report", 240), ("Slides", 200), ("Practice", 160)] {
                world.engine.addTask(title: title, importanceScore: 0.8, deadline: due, userOverrideMinutes: minutes)
            }
            let plan = world.engine.rankedPlan(at: morning)
            #expect(plan.allSatisfy { $0.quadrant == .q1 && $0.slackStatus == .guardRail })
            world.engine.settings = FocusSettings(focusMinutes: 5, breakMinutes: 5)
        }
        try registry.register("the work left on \"([^\"]+)\" drops until it is not urgent") { world, captures in
            world.engine.setUserOverrideMinutes(for: try world.task(titled: captures[0]).id, minutes: 20)
            #expect(try world.evaluation(titled: captures[0]).isUrgent == false)
        }
        try registry.register("an overdue resume task \"([^\"]+)\"") { world, captures in
            world.engine.addTask(title: captures[0], deadline: world.clock.now().addingTimeInterval(-86_400))
        }
        try registry.register("a guard-rail resume task \"([^\"]+)\"") { world, captures in
            world.engine.addTask(
                title: captures[0], importanceScore: 0.2, deadline: world.clock.now().addingTimeInterval(1_800)
            )
        }
        try registry.register("a second calm resume task due today") { world, _ in
            world.engine.addTask(
                title: "Second", importanceScore: 0.8, deadline: world.clock.now().addingTimeInterval(13 * 3_600),
                userOverrideMinutes: 10
            )
        }
        try registry.register("I start timing \"([^\"]+)\" for resume") { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.startMenuBarTimer(for: task.id) == .opened)
            world.clock.advance(by: 60)
        }
        try registry.register("I work ([0-9]+) seconds? on \"([^\"]+)\" for resume") { world, captures in
            let task = try world.task(titled: captures[1])
            #expect(world.engine.startMenuBarTimer(for: task.id) == .opened)
            world.clock.advance(by: try #require(Double(captures[0])))
            _ = try #require(world.engine.stopFocusSession())
        }
        try registry.register("I pause the resume timer") { world, _ in world.engine.pauseFocus() }
        try registry.register("I stop the resume timer") { world, _ in
            _ = try #require(world.engine.stopFocusSession())
        }
        try registry.register("the resume focus block finishes") { world, _ in
            world.clock.advance(by: 240)
            world.engine.tick()
            #expect(world.engine.phase == .breakTime)
        }
        try registry.register("the resume break ends") { world, _ in
            world.clock.advance(by: 300)
            world.engine.tick()
            #expect(world.engine.phase == .breakOver)
        }
        try registry.register("I complete the most recently timed resume task") { world, _ in
            let id = try #require(world.engine.sessions.last?.taskID)
            world.engine.completeTask(id)
        }
        try registry.register("the resume clock advances one day") { world, _ in world.clock.advance(by: 86_400) }
        try registerOrderAssertions(on: registry)
    }

    private static func registerOrderAssertions(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the resume priority list is \"([^\"]+)\"") { world, captures in
            let expected = captures[0].components(separatedBy: ", ")
            let now = world.clock.now()
            let app = world.engine.planningTaskGroups(for: world.engine.rankedPlan(at: now), at: now, calendar: calendar)
            #expect((app.today + app.undated).map(\.title) == expected)
            #expect(groups(for: world).main.map(\.title) == expected)
        }
        try registry.register("the resume Today group is \"([^\"]+)\"") { world, captures in
            #expect(groups(for: world).today.map(\.title) == captures[0].components(separatedBy: ", "))
        }
        try registry.register("the resume Today group is empty") { world, _ in #expect(groups(for: world).today.isEmpty) }
        try registry.register("the resume menu bar next task is \"([^\"]+)\"") { world, captures in
            #expect(world.engine.menuBarTaskSelection(calendar: calendar).next?.task.title == captures[0])
        }
        try registry.register("every resume next marker shows \"([^\"]+)\"") { world, captures in
            let now = world.clock.now()
            let app = world.engine.planningTaskGroups(for: world.engine.rankedPlan(at: now), at: now, calendar: calendar)
            let widget = world.engine.taskWidgetSnapshot()
            #expect((app.today.first ?? app.undated.first)?.title == captures[0], "Tasks list NEXT #1")
            #expect(app.main.first?.title == captures[0], "Tasks radar")
            let upNext = widget.taskGroups(at: now, calendar: calendar)
            #expect((upNext.today.first ?? upNext.undated.first)?.title == captures[0], "Up Next widget")
            #expect(widget.nextTasks(at: now, calendar: calendar).first?.title == captures[0], "Widget radar and quadrants")
            #expect(world.engine.menuBarTaskSelection(calendar: calendar).next?.task.title == captures[0], "Menu bar")
        }
        try registry.register("the resume menu bar remaining tasks are \"([^\"]+)\"") { world, captures in
            let remaining = world.engine.menuBarTaskSelection(calendar: calendar).remaining
            #expect(remaining.map(\.task.title) == captures[0].components(separatedBy: ", "))
        }
    }

    private static func groups(for world: YishiBDDWorld) -> PlanningListGroups<TaskWidgetItem> {
        world.engine.taskWidgetSnapshot().taskGroups(at: world.clock.now(), calendar: calendar)
    }
}
