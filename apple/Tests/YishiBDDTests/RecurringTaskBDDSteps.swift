import Foundation
import Testing
@testable import YishiCore

@MainActor
enum RecurringTaskBDDSteps {
    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .gmt
        return value
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a daily task with notes \"([^\"]+)\"") { world, captures in
            world.engine.deviceCalendar = { calendar }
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
        try registerMoveSteps(on: registry)
        try registerPreviousOccurrenceSteps(on: registry)
    }

    private static func registerPreviousOccurrenceSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"a daily task whose occurrences took (\d+), (\d+) and (\d+) minutes"#) { world, captures in
            let rule = TaskRepeatRule(.daily)
            var task = try #require(world.engine.addTask(title: "Report", repeatRule: rule, calendar: calendar))
            for minutes in captures.compactMap(Double.init) {
                if minutes > 0 {
                    world.engine.launchFocus(on: task.id)
                    world.clock.advance(by: minutes * 60)
                }
                _ = world.engine.completeTask(task.id)
                task = try #require(world.engine.incompleteTasks.first { $0.recurrencePredecessorID == task.id })
            }
            world.originalRecurringTaskID = task.id
        }
        try registry.register(#"the form shows "([^"]*)" as its previous occurrences"#) { world, captures in
            let task = try #require(world.engine.incompleteTasks.first { $0.id == world.originalRecurringTaskID })
            #expect(world.engine.previousOccurrenceMinutes(for: task).map(String.init).joined(separator: ", ") == captures[0])
        }
    }

    private static func registerMoveSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let move = "a daily all-day task made in \"([^\"]+)\" by a person who is now in \"([^\"]+)\""
        try registry.register(move) { world, captures in
            var home = calendar, away = calendar
            home.timeZone = try #require(TimeZone(identifier: captures[0]))
            away.timeZone = try #require(TimeZone(identifier: captures[1]))
            world.engine.deviceCalendar = { [away] in away }
            world.clock.set(try #require(away.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9))))
            _ = try #require(world.engine.addTask(
                title: "Vitamins", deadline: TaskItem.encodedAllDayDeadline(for: world.clock.now(), calendar: away),
                isDueAllDay: true, repeatRule: TaskRepeatRule(.daily), calendar: home
            ))
        }
        try registry.register("completing it at ([0-9]+):00 on ten days in a row leaves no day without it") { world, captures in
            let away = world.engine.deviceCalendar()
            for offset in 0..<10 {
                let day = try #require(away.date(from: DateComponents(
                    year: 2026, month: 12, day: 20 + offset, hour: Int(captures[0])
                )))
                world.clock.set(day)
                let task = try #require(world.engine.incompleteTasks.first)
                #expect(task.deadline == TaskItem.encodedAllDayDeadline(for: day, calendar: away))
                world.engine.completeTask(task.id)
            }
        }
    }
}
