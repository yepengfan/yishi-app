import Foundation
import Testing
@testable import YishiCore

@MainActor
enum TaskRankingBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let task = "I add a ranking task \"([^\"]+)\" with importance ([0-9.]+) due (in|)\\s?([0-9]+) hours?( ago|)"
            + " that needs ([0-9]+) minutes"
        try registry.register(task) { world, captures in
            let hours = try #require(Double(captures[3])) * (captures[4].isEmpty ? 1 : -1)
            let importance = try #require(Double(captures[1]))
            _ = try #require(world.engine.addTask(
                title: captures[0], importanceScore: importance,
                deadline: world.clock.now().addingTimeInterval(hours * 3_600),
                userOverrideMinutes: Int(captures[5]), select: false
            ))
        }
        try registry.register("with any ids the order is \"([^\"]+)\"") { world, captures in
            let expected = captures[0].components(separatedBy: ", ")
            #expect(world.engine.rankedPlan().map(\.task.title) == expected)
            let wrong = (0..<100).count { _ in
                let tasks = world.engine.tasks.map { task in
                    TaskItem(
                        title: task.title, importanceScore: task.importanceScore, deadline: task.deadline,
                        userOverrideMinutes: task.userOverrideMinutes, createdAt: task.createdAt
                    )
                }
                return PlanningEngine.evaluate(tasks: tasks, sessions: [], now: world.clock.now()).map(\.task.title) != expected
            }
            #expect(wrong == 0)
        }
        try registry.register("task \"([^\"]+)\" should have ([0-9]+) minutes left") { world, captures in
            let estimate = try world.evaluation(titled: captures[0]).estimate
            #expect(estimate.remainingMinutes == Double(captures[1]))
        }
        try registry.register("a daily task completed ([0-9]+) times after ([0-9]+) minutes of focus") { world, captures in
            let count = try #require(Int(captures[0])), minutes = try #require(Double(captures[1]))
            world.engine.addTask(
                title: "Habit", deadline: world.clock.now(), select: false, repeatRule: TaskRepeatRule(.daily)
            )
            for _ in 0..<count {
                let habit = try #require(world.engine.incompleteTasks.first { $0.title == "Habit" })
                world.engine.launchFocus(on: habit.id)
                world.clock.advance(by: minutes * 60)
                _ = try #require(world.engine.completeFocusedTask())
                world.clock.advance(by: 86_400)
            }
        }
    }
}
