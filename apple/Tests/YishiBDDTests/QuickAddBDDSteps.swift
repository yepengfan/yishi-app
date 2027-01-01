import Foundation
import Testing
@testable import YishiCore
@testable import YishiUI

@MainActor
enum QuickAddBDDSteps {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"I type "([^"]*)" in the small New Task sheet"#) { world, captures in
            var draft = QuickAddDraft()
            draft.title = captures[0]
            world.quickAddDraft = draft
        }
        try registry.register("I choose (today|tomorrow|next Monday) and an estimate of ([0-9]+) minutes") { world, captures in
            let day: DueChoice.Day = ["today": .today, "tomorrow": .tomorrow][captures[0]] ?? .nextMonday
            world.quickAddDraft?.due.choose(day, now: world.clock.now(), calendar: calendar)
            world.quickAddDraft?.minutes = Int(captures[1])
        }
        try registry.register("I choose a time one hour ago") { world, _ in
            world.quickAddDraft?.due.choose(.other, now: world.clock.now(), calendar: calendar)
            world.quickAddDraft?.due.date = world.clock.now().addingTimeInterval(-3_600)
        }
        try registry.register(#"the sheet says "([^"]+)" in English and "([^"]+)" in Chinese"#) { world, captures in
            let place = try #require(try place(in: world))
            for (language, text) in zip(["en", "zh-Hans"], captures) {
                #expect(PlanningFormatting.quickAddPlace(place, locale: Locale(identifier: language)) == text)
            }
        }
        try registry.register("the sheet says nothing about the place") { world, _ in
            let place = try place(in: world)
            #expect(place == nil)
        }
        try registry.register("I add the task from the small New Task sheet") { world, _ in
            let draft = try #require(world.quickAddDraft)
            world.engine.addTask(draft, calendar: calendar)
        }
        try registry.register("no task is added") { world, _ in
            #expect(world.engine.tasks.isEmpty)
        }
        try registry.register("the new task is where the sheet said") { world, _ in
            let place = try #require(try place(in: world))
            let now = world.clock.now()
            let groups = PlanningTaskGroups(tasks: world.engine.tasks, now: now, calendar: calendar, timeZone: .gmt)
            let task = try #require(world.engine.tasks.first)
            let estimate = DurationEstimator.estimate(for: task, allTasks: world.engine.tasks, sessions: [])
            let evaluation = PlanningEngine.evaluateSingle(task: task, estimate: estimate, now: now, calendar: calendar)
            #expect(groups.today.count == (place.section == .today ? 1 : 0))
            #expect(groups.later.count == (place.section == .later ? 1 : 0))
            #expect(evaluation.isUrgent == place.isUrgent)
            #expect((evaluation.slackStatus == .overdue) == place.isOverdue)
            #expect(evaluation.estimate.activeEstimateMinutes == place.minutes)
        }
        let defaults = #"task "([^"]+)" is important, has no date, no reminder and an automatic estimate"#
        try registry.register(defaults) { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(task.importanceScore == TaskImportancePreset.important.score)
            #expect(task.deadline == nil)
            #expect(task.reminder == nil)
            #expect(task.userOverrideMinutes == nil)
        }
    }

    private static func place(in world: YishiBDDWorld) throws -> QuickAddDraft.Place? {
        world.engine.place(of: try #require(world.quickAddDraft), calendar: calendar)
    }
}
