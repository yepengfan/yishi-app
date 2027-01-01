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
            let due = morning.addingTimeInterval(11 * 3_600)
            // Once all are overdue only their age tells them apart.
            for (age, title, minutes) in [(3.0, "Report", 240), (2, "Slides", 200), (1, "Practice", 160)] {
                world.clock.set(morning.addingTimeInterval(-age))
                world.engine.addTask(title: title, importanceScore: 0.8, deadline: due, userOverrideMinutes: minutes)
            }
            world.clock.set(morning)
            let plan = world.engine.rankedPlan(at: morning)
            #expect(plan.allSatisfy { $0.quadrant == .q1 && $0.slackStatus == .guardRail })
            world.engine.settings = FocusSettings(focusMinutes: 5, breakMinutes: 5)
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
        try registry.register("a resume task \"([^\"]+)\" due in ([0-9]+) days") { world, captures in
            let days = try #require(Double(captures[1]))
            world.engine.addTask(title: captures[0], deadline: world.clock.now().addingTimeInterval(days * 86_400))
        }
        try registry.register("a daily resume task \"([^\"]+)\" due today") { world, captures in
            world.engine.addTask(
                title: captures[0], importanceScore: 0.3, deadline: world.clock.now().addingTimeInterval(13 * 3_600),
                userOverrideMinutes: 10, repeatRule: TaskRepeatRule(.daily), calendar: calendar
            )
        }
        try registerActions(on: registry)
        try registerOrderAssertions(on: registry)
    }

    private static func registerActions(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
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
        try registry.register("I (complete|delete) \"([^\"]+)\" for resume") { world, captures in
            let id = try world.task(titled: captures[1]).id
            if captures[0] == "complete" { world.engine.completeTask(id) } else { world.engine.deleteTask(id) }
        }
        try registry.register("I undo that completion for resume") { world, _ in world.engine.undoTaskCompletion() }
        try registry.register("I move \"([^\"]+)\" to tomorrow for resume") { world, captures in
            world.engine.moveTask(try world.task(titled: captures[0]).id, to: .tomorrow, calendar: calendar)
        }
        try registry.register("the resume clock advances (one day|[0-9]+ days)") { world, captures in
            world.clock.advance(by: 86_400 * (Double(captures[0].prefix { $0 != " " }) ?? 1))
        }
        try registry.register("the work left on \"([^\"]+)\" drops until it is not urgent") { world, captures in
            world.engine.setUserOverrideMinutes(for: try world.task(titled: captures[0]).id, minutes: 20)
            #expect(try world.evaluation(titled: captures[0]).isUrgent == false)
        }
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
            let widget = snapshot(of: world)
            #expect((app.today.first ?? app.undated.first)?.title == captures[0], "Tasks list NEXT #1")
            #expect(app.main.first?.title == captures[0], "Tasks radar")
            let upNext = widget.taskGroups(at: now, calendar: calendar)
            #expect((upNext.today.first ?? upNext.undated.first)?.title == captures[0], "Up Next widget")
            #expect(widget.nextTasks(at: now, calendar: calendar).first?.title == captures[0], "Widget radar and quadrants")
            #expect(world.engine.menuBarTaskSelection(calendar: calendar).next?.task.title == captures[0], "Menu bar")
        }
        try registry.register("a widget loaded now shows \"([^\"]+)\" first after ([0-9]+) midnights?") { world, captures in
            let widget = snapshot(of: world)
            var date = world.clock.now()
            for _ in 0..<(try #require(Int(captures[1]))) {
                let midnight = try #require(calendar.dateInterval(of: .day, for: date)?.end)
                #expect(widget.refreshDates(after: date, calendar: calendar).contains(midnight))
                date = midnight
            }
            let entry = widget.recalculated(at: date, calendar: calendar)
            #expect(entry.taskGroups(at: date, calendar: calendar).main.first?.title == captures[0])
            #expect(entry.todayTasks(at: date, calendar: calendar).open.first?.title == captures[0])
        }
        try registry.register("every time zone shows \"([^\"]+)\" first") { world, captures in
            let now = world.clock.now()
            for zone in ["Pacific/Auckland", "America/Los_Angeles"] {
                var calendar = calendar
                calendar.timeZone = try #require(TimeZone(identifier: zone))
                let app = world.engine.planningTaskGroups(for: world.engine.rankedPlan(at: now), at: now, calendar: calendar)
                let widget = world.engine.taskWidgetSnapshot(calendar: calendar).taskGroups(at: now, calendar: calendar)
                #expect([app.main.first?.title, widget.main.first?.title] == [captures[0], captures[0]], "\(zone)")
            }
        }
        try registry.register("the resume menu bar remaining tasks are \"([^\"]+)\"") { world, captures in
            let remaining = world.engine.menuBarTaskSelection(calendar: calendar).remaining
            #expect(remaining.map(\.task.title) == captures[0].components(separatedBy: ", "))
        }
    }

    private static func groups(for world: YishiBDDWorld) -> PlanningListGroups<TaskWidgetItem> {
        snapshot(of: world).taskGroups(at: world.clock.now(), calendar: calendar)
    }

    private static func snapshot(of world: YishiBDDWorld) -> TaskWidgetSnapshot {
        world.engine.taskWidgetSnapshot(calendar: calendar)
    }
}
