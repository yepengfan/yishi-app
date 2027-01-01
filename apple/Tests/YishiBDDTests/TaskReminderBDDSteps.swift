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
        TaskReminderRequest.desired(for: world.engine.tasks, after: world.clock.now())
    }
}
