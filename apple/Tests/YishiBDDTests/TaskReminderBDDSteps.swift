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
    }

    private static func desired(in world: YishiBDDWorld) -> [TaskReminderRequest] {
        TaskReminderRequest.desired(for: world.engine.tasks, after: world.clock.now())
    }
}
