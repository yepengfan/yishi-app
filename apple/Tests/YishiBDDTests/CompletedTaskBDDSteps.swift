import Foundation
import Testing
@testable import YishiCore
@testable import YishiUI

@MainActor
final class CompletedTaskBDDWorld {
    var query = ""
    var tasksBefore: [TaskItem] = []
    var sessionsBefore: [FocusSession] = []
}

@MainActor
enum CompletedTaskBDDSteps {
    private static func calendar(_ locale: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = Locale(identifier: locale)
        return calendar
    }

    private static func date(_ text: String) throws -> Date {
        try Date(text, strategy: Date.ParseStrategy(
            format: """
            \(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \
            \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)
            """,
            locale: Locale(identifier: "en_US_POSIX"), timeZone: .gmt
        ))
    }

    private static func days(in world: YishiBDDWorld) -> [CompletedTaskDay] {
        world.engine.completedTaskDays(matching: world.completed.query, calendar: calendar("en_US"))
    }

    private static func undo(in world: YishiBDDWorld) -> UndoableAction? {
        UndoableAction(
            on: .tasks, engine: world.engine, at: world.clock.now(), calendar: calendar("en_US"),
            locale: Locale(identifier: "en_US")
        )
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let time = #"(\d{4}-\d\d-\d\d \d\d:\d\d)"#
        try registry.register("it is " + time) { world, captures in
            world.clock.set(try date(captures[0]))
        }
        try registry.register(#""([^"]+)" was completed on "# + time + " without focus") { world, captures in
            addCompleted(captures[0], at: try date(captures[1]), minutes: 0, to: world)
        }
        try registry.register(#""([^"]+)" was completed on "# + time + #" after (\d+) minutes of focus"#) { world, captures in
            addCompleted(captures[0], at: try date(captures[1]), minutes: try #require(Double(captures[2])), to: world)
        }
        try registry.register(#"the Completed days read "([^"]+)" in "([^"]+)""#) { world, captures in
            let titles = days(in: world).map {
                PlanningFormatting.completedDayTitle($0.day, relativeTo: world.clock.now(), calendar: calendar(captures[1]))
            }
            #expect(titles.joined(separator: "; ") == captures[0])
        }
        try registry.register(#"the Completed page lists "([^"]*)""#) { world, captures in
            #expect(days(in: world).flatMap(\.tasks).map(\.title).joined(separator: "; ") == captures[0])
        }
        try registry.register(#"the Completed row of "([^"]+)" says "([^"]+)" in Chinese"#) { world, captures in
            let task = try #require(days(in: world).flatMap(\.tasks).first { $0.title == captures[0] })
            #expect(PlanningFormatting.completedDetail(of: task, calendar: calendar("zh_CN")) == captures[1])
        }
        try registry.register(#"I search the Completed page for "([^"]+)""#) { world, captures in
            world.completed.query = captures[0]
        }
        try registerUndoSteps(on: registry)
    }

    private static func registerUndoSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"I (restore|delete) "([^"]+)" on the Completed page"#) { world, captures in
            world.completed.tasksBefore = world.engine.tasks
            world.completed.sessionsBefore = world.engine.sessions
            let id = try world.task(titled: captures[1]).id
            if captures[0] == "restore" { world.engine.restoreTask(id) } else { world.engine.deleteTask(id) }
        }
        try registry.register(#"the undo message reads "([^"]+)" in English"#) { world, captures in
            #expect(undo(in: world)?.message == captures[0])
        }
        try registry.register("no undo message shows") { world, _ in #expect(undo(in: world) == nil) }
        try registry.register(#"I press Undo after (\d+) seconds?"#) { world, captures in
            let action = try #require(undo(in: world))
            world.clock.advance(by: try #require(Double(captures[0])))
            world.engine.tick()
            action.press(world.engine, feedback: world.touchFeedback)
        }
        try registry.register("every task and focus session is as it was before") { world, _ in
            #expect(world.engine.tasks == world.completed.tasksBefore)
            #expect(world.engine.sessions == world.completed.sessionsBefore)
            let saved = try world.store.load()
            #expect(saved?.tasks == world.completed.tasksBefore)
            #expect(undo(in: world) == nil)
        }
    }

    private static func addCompleted(_ title: String, at end: Date, minutes: Double, to world: YishiBDDWorld) {
        let task = TaskItem(title: title, isCompleted: true, createdAt: end.addingTimeInterval(-86_400), completedAt: end)
        world.engine.tasks.append(task)
        guard minutes > 0 else { return }
        // Two blocks, so the row has to add them up.
        for (offset, share) in [(1.0, 0.8), (0, 0.2)] {
            let blockEnd = end.addingTimeInterval(-offset * 3_600)
            world.engine.sessions.append(FocusSession(
                taskID: task.id, taskTitle: title, startedAt: blockEnd.addingTimeInterval(-minutes * share * 60),
                endedAt: blockEnd, plannedSeconds: 25 * 60, actualSeconds: minutes * share * 60, outcome: .completed
            ))
        }
    }
}
