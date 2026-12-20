import Foundation
import Testing
import YishiCore

@MainActor
enum TaskStepBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registerEditor(on: registry)
        try registerActions(on: registry)
        try registerProgress(on: registry)
    }

    private static func registerEditor(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I paste a three-line checklist into task \"([^\"]+)\"") { world, captures in
            let task = try world.task(titled: captures[0])
            var steps = task.steps
            steps.appendStepTitles(TaskStep.pastedTitles("- Outline\n\n* Draft\n3. Review"))
            updateChecklist(steps, for: task, in: world)
        }
        try registry.register("I rename, move and clear steps on task \"([^\"]+)\"") { world, captures in
            let task = try world.task(titled: captures[0])
            var steps = task.steps
            let review = try #require(steps.last)
            steps.editStepTitle(review.id, title: " Proofread ")
            steps.moveSteps(from: IndexSet(integer: 2), to: 0)
            let draft = try #require(steps.last)
            steps.editStepTitle(draft.id, title: " ")
            updateChecklist(steps, for: task, in: world)
        }
        try registry.register("task \"([^\"]+)\" has steps \"([^\"]+)\" in that order") { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(task.steps.map(\.title) == captures[1].components(separatedBy: ","))
        }
    }

    private static func updateChecklist(_ steps: [TaskStep], for task: TaskItem, in world: YishiBDDWorld) {
        world.engine.updateTask(
            task.id, title: task.title, importanceScore: task.importanceScore, deadline: task.deadline,
            userOverrideMinutes: task.userOverrideMinutes, isDueAllDay: task.isDueAllDay,
            notes: task.notes, repeatRule: task.recurrence?.rule, steps: steps
        )
    }

    private static func registerActions(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I check all steps on task \"([^\"]+)\"") { world, captures in
            let task = try world.task(titled: captures[0])
            var askingToComplete = false
            for step in task.steps {
                askingToComplete = world.engine.checkStep(step.id, in: .task(task.id), offersUndo: false)
                #expect(askingToComplete == (step.id == task.steps.last?.id))
            }
            #expect(askingToComplete)
        }
        try registry.register("I confirm completing the step checklist's task \"([^\"]+)\"") { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.completeTaskWithDoneSteps(task.id) != nil)
        }
        try registry.register("I check the current step while timing task \"([^\"]+)\"") { world, captures in
            let task = try world.task(titled: captures[0])
            world.engine.launchFocus(on: task.id)
            let step = try #require(task.nextStep)
            #expect(!world.engine.checkStep(step.id, in: .task(task.id), offersUndo: true))
            world.clock.advance(by: 1)
            world.engine.tick()
            #expect(world.engine.activeSession?.elapsedActiveSeconds(at: world.clock.now()) == 1)
        }
        try registry.register("I undo the timer step") { world, _ in
            world.engine.undoTaskStepCheck()
        }
    }

    private static func registerProgress(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("task \"([^\"]+)\" shows next step \"([^\"]+)\" with (\\d+) of (\\d+) done") { world, captures in
            let task = try world.evaluation(titled: captures[0]).task
            #expect(task.nextStep?.title == captures[1])
            #expect(task.doneStepCount == Int(captures[2]))
            #expect(task.stepProgress.total == Int(captures[3]))
        }
        try registry.register("task \"([^\"]+)\" has no next step") { world, captures in
            let task = try world.evaluation(titled: captures[0]).task
            #expect(task.nextStep == nil)
        }
        try registry.register("the open repeat has unchecked steps \"([^\"]+)\"") { world, captures in
            let successor = try #require(world.engine.incompleteTasks.first)
            #expect(successor.steps.map(\.title) == captures[0].components(separatedBy: ","))
            #expect(successor.doneStepCount == 0)
        }
    }
}
