import Foundation
import Testing
import YishiCore

@MainActor
enum RecurringTaskBDDSteps {
    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .gmt
        return value
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a daily task with notes \"([^\"]+)\"") { world, captures in
            let task = world.engine.addTask(
                title: "Report", notes: captures[0], repeatRule: TaskRepeatRule(.daily), calendar: calendar
            )
            world.originalRecurringTaskID = try #require(task?.id)
        }
        try registry.register("I complete the original recurring task") { world, _ in
            _ = world.engine.completeTask(try #require(world.originalRecurringTaskID))
        }
        try registry.register("the completed instance has no repeat rule and one successor is open") { world, _ in
            #expect(world.engine.completedTasks.first?.id == world.originalRecurringTaskID)
            #expect(world.engine.completedTasks.first?.recurrence == nil)
            #expect(world.engine.incompleteTasks.count == 1)
            #expect(world.engine.incompleteTasks.first?.recurrence?.rule.preset == .daily)
        }
        try registry.register("I undo the recurring completion") { world, _ in
            _ = world.engine.undoTaskCompletion()
        }
        try registry.register("the original recurring task is the only open instance") { world, _ in
            #expect(world.engine.completedTasks.isEmpty)
            #expect(world.engine.incompleteTasks.count == 1)
            #expect(world.engine.incompleteTasks.first?.id == world.originalRecurringTaskID)
            #expect(world.engine.incompleteTasks.first?.recurrence?.rule.preset == .daily)
        }
        try registry.register("I reload the recurring task store") { world, _ in
            world.reloadEngineFromStore()
        }
        try registry.register("the open successor has notes \"([^\"]+)\"") { world, captures in
            #expect(world.engine.incompleteTasks.first?.notes == captures[0])
        }
        try registry.register("I restore the original recurring task from Completed") { world, _ in
            _ = world.engine.restoreTask(try #require(world.originalRecurringTaskID))
        }
        try registry.register("the restored original is standalone and the successor still repeats") { world, _ in
            let original = world.engine.incompleteTasks.first { $0.id == world.originalRecurringTaskID }
            let successor = world.engine.incompleteTasks.first { $0.id != world.originalRecurringTaskID }
            #expect(original != nil)
            #expect(original?.recurrenceSeriesID == nil)
            #expect(original?.recurrence == nil)
            #expect(successor?.recurrence?.rule.preset == .daily)
        }
        try registry.register("three days pass without completing the recurring task") { world, _ in
            world.clock.advance(by: 3 * 24 * 60 * 60)
            #expect(world.engine.incompleteTasks.map(\.id) == [world.originalRecurringTaskID])
        }
        try registry.register("the successor is due tomorrow") { world, _ in
            let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: world.engine.currentDate))
            let expected = TaskItem.encodedAllDayDeadline(for: tomorrow, calendar: calendar)
            #expect(world.engine.incompleteTasks.first?.deadline == expected)
        }
        try registry.register("I delete the open successor") { world, _ in
            let successor = try #require(world.engine.incompleteTasks.first)
            world.engine.deleteTask(successor.id)
        }
        try registry.register("the original remains in Completed and no successor is open") { world, _ in
            #expect(world.engine.incompleteTasks.isEmpty)
            #expect(world.engine.completedTasks.map(\.id) == [world.originalRecurringTaskID])
        }
    }
}
