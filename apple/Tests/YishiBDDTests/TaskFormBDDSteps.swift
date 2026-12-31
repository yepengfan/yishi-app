import Foundation
import Testing
@testable import YishiCore
@testable import YishiUI

/// The rules of the date menu, which the small New Task sheet and the full form share.
@MainActor
enum TaskFormBDDSteps {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registerChoices(on: registry)
        try registerOutcomes(on: registry)
    }

    private static func registerChoices(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("an empty task form at reference time") { world, _ in
            world.taskTiming = TaskTiming()
        }
        let weekly = "a task form for a weekly task due today at (\\d+):(\\d+) with a reminder 5 minutes before"
        try registry.register(weekly) { world, captures in
            let due = try #require(calendar.date(
                bySettingHour: Int(captures[0]) ?? 0, minute: Int(captures[1]) ?? 0, second: 0, of: world.clock.now()
            ))
            let task = try #require(world.engine.addTask(
                title: "Report", deadline: due, reminder: .fiveMinutesBefore,
                repeatRule: TaskRepeatRule(.weekly), calendar: calendar
            ))
            world.taskTiming = TaskTiming(task, calendar: calendar)
        }
        try registry.register("I choose (Today|Tomorrow|Next Monday|Other|No date) in the date menu") { world, captures in
            let days: [String: DueChoice.Day] = [
                "Today": .today, "Tomorrow": .tomorrow, "Next Monday": .nextMonday, "Other": .other, "No date": .none
            ]
            world.taskTiming.due.choose(try #require(days[captures[0]]), now: world.clock.now(), calendar: calendar)
        }
        try registry.register("I turn All day (on|off)") { world, captures in
            world.taskTiming.due.isAllDay = captures[0] == "on"
        }
        try registry.register("I choose a daily repeat") { world, _ in
            world.taskTiming.setRepeatRule(TaskRepeatRule(.daily), now: world.clock.now(), calendar: calendar)
        }
        try registry.register("I remove the reminder") { world, _ in
            world.taskTiming.reminder = nil
        }
    }

    private static func registerOutcomes(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"the date menu says "([^"]+)" in English and "([^"]+)" in Chinese"#) { world, captures in
            for (language, text) in zip(["en_US", "zh-Hans"], captures) {
                let shown = PlanningFormatting.dueValue(
                    of: world.taskTiming.due, now: world.clock.now(), calendar: calendar, locale: Locale(identifier: language)
                )
                #expect(shown.replacing("\u{202F}", with: " ") == text)
            }
        }
        try registry.register(#"the task is due (all day|at a time) with the reminder "([^"]+)""#) { world, captures in
            let timing = world.taskTiming
            let isAllDay = captures[0] == "all day"
            let deadline = try #require(timing.due.deadline(calendar: calendar))
            #expect(timing.due.isAllDay == isAllDay)
            #expect(timing.reminder == TaskReminder(rawValue: captures[1]))
            let date = try #require(timing.due.date)
            #expect(deadline == (isAllDay ? TaskItem.encodedAllDayDeadline(for: date, calendar: calendar) : date))
        }
        try registry.register("the date has a row of its own") { world, _ in
            #expect(world.taskTiming.due.day(now: world.clock.now(), calendar: calendar) == .other)
        }
        try registry.register("the task has no date, no reminder and no repeat") { world, _ in
            #expect(world.taskTiming.due.deadline(calendar: calendar) == nil)
            #expect(world.taskTiming.reminder == nil)
            #expect(world.taskTiming.repeatRule == TaskRepeatRule(.never))
        }
        try registry.register("the task has a date and no reminder") { world, _ in
            #expect(world.taskTiming.due.date != nil)
            #expect(world.taskTiming.reminder == nil)
        }
    }
}
