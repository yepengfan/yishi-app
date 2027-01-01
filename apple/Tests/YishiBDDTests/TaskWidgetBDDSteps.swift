import Foundation
import Testing
@testable import YishiCore
@testable import YishiUI

@MainActor
enum TaskWidgetBDDSteps {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private static func sideCounts(in world: YishiBDDWorld) -> [String] {
        let snapshot = world.engine.taskWidgetSnapshot()
        return ["en", "zh-Hans"].map(Locale.init(identifier:)).flatMap { locale in
            [true, false].map {
                PlanningFormatting.urgencyCount(snapshot.taskCount(isUrgent: $0), isUrgent: $0, locale: locale)
            }
        }
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registerSnapshotSteps(on: registry)
        try registerActionSteps(on: registry)
        try registerRepeatingSteps(on: registry)
    }

    private static func registerSnapshotSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("widget tasks with different priority, due dates and quadrants") { world, _ in
            world.engine.addTask(title: "Undated", importanceScore: 0.1)
            world.engine.addTask(title: "Tomorrow", deadline: world.clock.now().addingTimeInterval(86_400))
            world.engine.addTask(title: "Overdue", deadline: world.clock.now().addingTimeInterval(-60))
        }
        try registry.register("the widget follows the current Tasks order") { world, _ in
            let snapshot = world.engine.taskWidgetSnapshot()
            #expect(snapshot.nextTasks(at: world.clock.now(), calendar: calendar).map(\.title)
                == ["Overdue", "Undated", "Tomorrow"])
        }
        let groupStep = "the widget groups overdue and undated tasks in the main list and tomorrow's task under Later"
        try registry.register(groupStep) { world, _ in
            let groups = world.engine.taskWidgetSnapshot().taskGroups(at: world.clock.now(), calendar: calendar)
            #expect(groups.main.map(\.title) == ["Overdue", "Undated"])
            #expect(groups.later.map(\.title) == ["Tomorrow"])
        }
        try registry.register("the widget keeps the radar's quadrant membership and counts") { world, _ in
            let snapshot = world.engine.taskWidgetSnapshot()
            let buckets = snapshot.quadrantBuckets(at: world.clock.now(), calendar: calendar, limit: 4)
            for quadrant in EisenhowerQuadrant.allCases {
                let expected = world.engine.rankedPlan().filter { $0.quadrant == quadrant }
                let actual = buckets[quadrant]
                let visibleIDs = Set(actual?.visible.map(\.id) ?? [])
                #expect((actual?.total ?? 0) == expected.count)
                #expect((actual?.visible.count ?? 0) == min(expected.count, 4))
                #expect(visibleIDs.isSubset(of: Set(expected.map(\.id))))
            }
        }
        let sides = #"the quadrant widget says "([^"]+)" and "([^"]+)" in English and "([^"]+)" and "([^"]+)" in Chinese"#
        try registry.register(sides) { world, captures in
            #expect(sideCounts(in: world) == captures)
        }
        try registry.register("both numbers are the same as below the radar") { world, _ in
            let plan = world.engine.rankedPlan()
            let radar = ["en", "zh-Hans"].map(Locale.init(identifier:)).flatMap { locale in
                [true, false].map { PlanningFormatting.urgencyCount(plan, isUrgent: $0, locale: locale) }
            }
            #expect(sideCounts(in: world) == radar)
        }
        try registry.register("a task due today in the widget") { world, _ in
            world.engine.addTask(
                title: "Report", deadline: world.clock.now().addingTimeInterval(600), userOverrideMinutes: 12
            )
        }
        try registry.register("the widget refreshes at its timed deadline and at midnight") { world, _ in
            let now = world.clock.now()
            let midnight = try #require(calendar.dateInterval(of: .day, for: now)).end
            #expect(world.engine.taskWidgetSnapshot().refreshDates(after: now, calendar: calendar)
                == [now.addingTimeInterval(600), midnight])
        }
        try registry.register("I rename the task in the app") { world, _ in
            let task = try world.task(titled: "Report")
            world.engine.updateTask(
                task.id, title: "Revised report", importanceScore: task.importanceScore,
                deadline: task.deadline, userOverrideMinutes: task.userOverrideMinutes
            )
        }
        try registry.register("the widget publishes the changed title") { world, _ in
            #expect(world.engine.taskWidgetSnapshot().tasks.first?.title == "Revised report")
        }
    }

    private static func registerActionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I complete that task from the widget") { world, _ in
            world.clock.advance(by: 60)
            world.engine.completeWidgetTask(try world.task(titled: "Report").id, calendar: calendar)
        }
        try registry.register("the task is in the saved completed list") { world, _ in
            world.reloadEngineFromStore()
            #expect(world.engine.completedTasksSortedByRecency.map(\.title) == ["Report"])
        }
        try registry.register("the widget is empty with one of one tasks done today") { world, _ in
            let snapshot = world.engine.taskWidgetSnapshot()
            let today = snapshot.today(at: world.clock.now(), calendar: calendar)
            #expect(snapshot.tasks.isEmpty)
            #expect(today.completed == 1)
            #expect(today.total == 1)
        }
        try registry.register("I start that task from the widget") { world, _ in
            world.engine.startWidgetTask(try world.task(titled: "Report").id)
        }
        try registry.register("the widget shows the running task and hides play") { world, _ in
            let snapshot = world.engine.taskWidgetSnapshot()
            #expect(snapshot.focus(at: world.clock.now())?.title == "Report")
            #expect(!snapshot.canStart(at: world.clock.now()))
            #expect(world.engine.activeSession?.plannedSeconds == Double(world.engine.settings.focusMinutes * 60))
        }
        try registry.register("the widget stops focusing and the saved history contains the focus block") { world, _ in
            world.reloadEngineFromStore()
            #expect(world.engine.taskWidgetSnapshot().focus(at: world.clock.now()) == nil)
            #expect(world.engine.sessions.first?.actualSeconds == 60)
        }
        try registry.register("I interrupt the widget task's timer after ten minutes") { world, _ in
            world.clock.advance(by: 10 * 60)
            world.engine.stopFocusSession()
        }
        try registry.register("the widget shows the ten minutes as a partial effort dot") { world, _ in
            let snapshot = world.engine.taskWidgetSnapshot()
            #expect(snapshot.tasks.first?.effort.first == .partial(actualSeconds: 600))
            #expect(snapshot.canStart(at: world.clock.now()))
        }
        try registry.register("a widget task with one unchecked step") { world, _ in
            world.engine.addTask(title: "Report", steps: [TaskStep(title: "Review", order: 0)])
        }
        try registry.register("I tap the displayed widget step") { world, _ in
            let item = try #require(world.engine.taskWidgetSnapshot().tasks.first)
            let step = try #require(item.checklist?.next)
            world.engine.completeWidgetTask(item.id, displayedStepID: step.id)
        }
        try registry.register("the widget shows the checklist is done and the task is still open") { world, _ in
            let item = try #require(world.engine.taskWidgetSnapshot().tasks.first)
            let checklist = try #require(item.checklist)
            #expect(item.title == "Report")
            #expect(checklist.done == 1)
            #expect(checklist.total == 1)
            #expect(checklist.next == nil)
        }
    }

    private static func registerRepeatingSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        func rows(_ world: YishiBDDWorld, after seconds: Double) -> [TaskWidgetItem] {
            let date = world.clock.now().addingTimeInterval(seconds)
            return world.engine.taskWidgetSnapshot().nextTasks(at: date, calendar: calendar, includingDone: true)
        }
        try registry.register("a daily task in the widget") { world, _ in
            world.engine.addTask(
                title: "Report", deadline: world.clock.now().addingTimeInterval(600), repeatRule: TaskRepeatRule(.daily),
                calendar: calendar
            )
        }
        try registry.register("for 3 seconds the widget shows only the finished task") { world, _ in
            #expect(rows(world, after: 0).map(\.isDone) == [true])
            #expect(rows(world, after: 2.9).map(\.isDone) == [true])
        }
        try registry.register("after 3 seconds the widget shows its next date") { world, _ in
            let next = rows(world, after: 3)
            #expect(next.map(\.title) == ["Report"])
            #expect(next.map(\.isDone) == [false])
            let deadline = try #require(next.first?.deadline)
            #expect(deadline > world.clock.now().addingTimeInterval(600))
        }
        try registry.register("the widget shows the daily task once, open and still repeating") { world, _ in
            #expect(rows(world, after: 0).map(\.isDone) == [false])
            #expect(world.engine.tasks.count == 1)
            #expect(world.engine.tasks.first?.recurrence != nil)
        }
    }
}
