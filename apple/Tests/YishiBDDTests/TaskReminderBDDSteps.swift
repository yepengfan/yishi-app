import Foundation
import Testing
import YishiCore
@testable import YishiUI

@MainActor
enum TaskReminderBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#""([^"]+)" and "([^"]+)" have reminders in the same minute"#) { world, names in
            let minute = world.clock.now().addingTimeInterval(120)
            _ = try #require(world.engine.addTask(
                title: names[0], importanceScore: 0.2, deadline: minute, reminder: .atTime
            ))
            _ = try #require(world.engine.addTask(
                title: names[1], importanceScore: 0.9, deadline: minute.addingTimeInterval(30), reminder: .atTime
            ))
        }
        try registry.register(#""([^"]+)" has a reminder in the following minute"#) { world, names in
            _ = try #require(world.engine.addTask(
                title: names[0], deadline: world.clock.now().addingTimeInterval(180), reminder: .atTime
            ))
        }
        try registry.register(#"the device schedules (\d+) task reminders"#) { world, count in
            #expect(desired(in: world).count == Int(count[0]))
        }
        try registry.register("no task reminder is Time Sensitive") { world, _ in
            for reminder in desired(in: world) {
                let content = try TaskReminderCoordinator.notification(for: reminder).content
                #expect(content.interruptionLevel == .active)
            }
        }
        try registry.register(#"the first reminder lists "([^"]+)" then "([^"]+)""#) { world, names in
            #expect(desired(in: world).first?.members.map(\.title) == names)
        }
        try registry.register("I reconcile the pending task reminders") { world, _ in
            world.pendingTaskReminders = desired(in: world)
        }
        try registry.register(#"I complete the task "([^"]+)" before its reminder"#) { world, names in
            let task = try world.task(titled: names[0])
            world.engine.completeTask(task.id)
        }
        try registry.register(#"the device replaces the merged reminder with a single reminder for "([^"]+)""#) { world, names in
            let pending = try #require(world.pendingTaskReminders.first)
            let changes = TaskReminderChanges(desired: desired(in: world), pending: world.pendingTaskReminders)
            #expect(changes.cancel == [pending.id])
            #expect(changes.schedule.first?.members.map(\.title) == names)
        }
        try registerDeliveredSteps(on: registry)
        try registerPostponingSteps(on: registry)
        try registerDueTextSteps(on: registry)
    }

    private static func registerPostponingSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"the reminder of "([^"]+)" has just arrived"#) { world, names in
            _ = try #require(world.engine.addTask(
                title: names[0], deadline: world.clock.now().addingTimeInterval(60), reminder: .atTime
            ))
            world.pendingTaskReminders = desired(in: world)
            world.clock.advance(by: 60)
        }
        try registry.register(#""([^"]+)" has a reminder in (\d+) minutes"#) { world, captures in
            let due = world.clock.now().addingTimeInterval(Double(captures[1]).map { $0 * 60 } ?? 0)
            _ = try #require(world.engine.addTask(title: captures[0], deadline: due, reminder: .atTime))
        }
        try registry.register(#"I ask for the reminder of "([^"]+)" again in 10 minutes"#) { world, names in
            let task = try world.task(titled: names[0])
            let arrived = try #require(world.pendingTaskReminders.first { $0.taskID == task.id })
            let again = arrived.postponed(at: world.clock.now(), tasks: world.engine.tasks)
            // The device holds the new request, and the app reads it back after a restart.
            world.pendingTaskReminders = try [#require(again)]
        }
        try registry.register(#"I wait (\d+) minutes for the reminder"#) { world, captures in
            world.clock.advance(by: Double(captures[0]).map { $0 * 60 } ?? 0)
        }
        try registry.register(#"the device reminds me of "([^"]+)" in (\d+) minutes"#) { world, captures in
            let task = try world.task(titled: captures[0])
            let requests = desired(in: world)
            let request = try #require(requests.first { $0.members.contains { $0.taskID == task.id } })
            #expect(request.fireDate.timeIntervalSince(world.clock.now()) == Double(captures[1]).map { $0 * 60 })
            world.pendingTaskReminders = requests
        }
        try registry.register(#"no reminder of "([^"]+)" comes in the next hour"#) { world, _ in
            let end = world.clock.now().addingTimeInterval(3600)
            #expect(desired(in: world).allSatisfy { $0.fireDate > end })
        }
        try registry.register(#"I delete the task with the reminder "([^"]+)""#) { world, names in
            world.engine.deleteTask(try world.task(titled: names[0]).id)
        }
        try registry.register(#""([^"]+)" is due next week instead"#) { world, names in
            try change(names[0], in: world) { ($0.deadline?.addingTimeInterval(7 * 86_400), $0.reminder) }
        }
        try registry.register(#"I turn off the reminder of "([^"]+)""#) { world, names in
            try change(names[0], in: world) { ($0.deadline, nil) }
        }
    }

    private static func change(
        _ title: String, in world: YishiBDDWorld, to values: (TaskItem) -> (deadline: Date?, reminder: TaskReminder?)
    ) throws {
        let task = try world.task(titled: title)
        let (deadline, reminder) = values(task)
        world.engine.updateTask(
            task.id, title: task.title, importanceScore: task.importanceScore, deadline: deadline,
            userOverrideMinutes: nil, reminder: reminder
        )
    }

    private static func registerDueTextSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#""([^"]+)" is due today at (\d+):(\d+)"#) { world, captures in
            let due = day.addingTimeInterval(Double((Int(captures[1]) ?? 0) * 3600 + (Int(captures[2]) ?? 0) * 60))
            _ = try #require(world.engine.addTask(title: captures[0], deadline: due))
        }
        try registry.register(#""([^"]+)" is due all day today"#) { world, names in
            let due = TaskItem.encodedAllDayDeadline(for: day, calendar: calendar)
            _ = try #require(world.engine.addTask(title: names[0], deadline: due, isDueAllDay: true))
        }
        let says = #"a reminder of "([^"]+)" at (\d+):(\d+) (yesterday|today|tomorrow) says "#
            + #""([^"]+)" in English and "([^"]+)" in Chinese"#
        try registry.register(says) { world, captures in
            let offset = ["yesterday": -1, "today": 0, "tomorrow": 1][captures[3]] ?? 0
            let minutes = offset * 1440 + (Int(captures[1]) ?? 0) * 60 + (Int(captures[2]) ?? 0)
            let task = try world.task(titled: captures[0])
            let due = TaskReminderRequest.Due(date: try #require(task.deadline), isAllDay: task.isDueAllDay)
            for (language, locale, text) in [("en", "en_GB", captures[4]), ("zh-Hans", "zh_CN", captures[5])] {
                let url = try #require(Bundle.module.url(forResource: language, withExtension: "lproj"))
                var calendar = calendar
                calendar.locale = Locale(identifier: locale)
                let body = TaskReminderCoordinator.dueText(
                    for: due, on: day.addingTimeInterval(Double(minutes * 60)), calendar: calendar,
                    bundle: try #require(Bundle(url: url))
                )
                #expect(body == text)
            }
        }
    }

    /// 1 January 2027.
    private static let day = Date(timeIntervalSince1970: 1_798_761_600)
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private static func registerDeliveredSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#""([^"]+)" was reminded a minute ago"#) { world, names in
            let due = world.clock.now().addingTimeInterval(60)
            _ = try #require(world.engine.addTask(title: names[0], deadline: due, reminder: .atTime))
            world.pendingTaskReminders = desired(in: world)
            world.clock.advance(by: 120)
        }
        try registry.register(#"I rename the task "([^"]+)" to "([^"]+)""#) { world, names in
            let task = try world.task(titled: names[0])
            world.engine.updateTask(
                task.id, title: names[1], importanceScore: task.importanceScore, deadline: task.deadline,
                userOverrideMinutes: nil, reminder: task.reminder
            )
        }
        try registry.register(#"I move the deadline of "([^"]+)" to tomorrow"#) { world, names in
            let task = try world.task(titled: names[0])
            world.engine.updateTask(
                task.id, title: task.title, importanceScore: task.importanceScore,
                deadline: task.deadline?.addingTimeInterval(86_400), userOverrideMinutes: nil, reminder: task.reminder
            )
        }
        try registry.register(#"its delivered reminder (stays|is removed)"#) { world, captures in
            let reminder = try #require(world.pendingTaskReminders.first)
            let tasks = Dictionary(uniqueKeysWithValues: world.engine.tasks.map { ($0.id, $0) })
            #expect(reminder.hasCurrentMember(in: tasks) == (captures[0] == "stays"))
        }
    }

    private static func desired(in world: YishiBDDWorld) -> [TaskReminderRequest] {
        TaskReminderRequest.desired(
            for: world.engine.tasks, after: world.clock.now(), pending: world.pendingTaskReminders
        )
    }
}
