import Foundation
import Testing
@testable import YishiCore

@MainActor
enum NestedStepBDDSteps {
    private static let owner = #"(task|queue item) "([^"]+)""#

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registerEditing(on: registry)
        try registerChecking(on: registry)
        try registerAssertions(on: registry)
        try registerQueueItemCompletion(on: registry)
    }

    /// The task or queue item named in a step, as a timer target, with its title and steps.
    private static func resolve(
        _ kind: String, _ title: String, in world: YishiBDDWorld
    ) throws -> (target: TimerTarget, steps: [TaskStep]) {
        if kind == "task" {
            let task = try world.task(titled: title)
            return (.task(task.id), task.steps)
        }
        for queue in world.engine.queues {
            if let item = queue.items.first(where: { $0.title == title }) {
                return (.queueItem(queueID: queue.id, itemID: item.id), item.steps)
            }
        }
        throw GherkinStepError.assertionFailed("Queue item titled '\(title)' not found")
    }

    private static func save(_ steps: [TaskStep], to target: TimerTarget, in world: YishiBDDWorld) throws {
        switch target {
        case .task(let id):
            let task = try #require(world.engine.tasks.first { $0.id == id })
            world.engine.updateTask(
                task.id, title: task.title, importanceScore: task.importanceScore, deadline: task.deadline,
                userOverrideMinutes: task.userOverrideMinutes, isDueAllDay: task.isDueAllDay,
                notes: task.notes, repeatRule: task.recurrence?.rule, steps: steps
            )
        case .queueItem(let queueID, let itemID):
            let item = try #require(world.engine.queues.first { $0.id == queueID }?.items.first { $0.id == itemID })
            world.engine.updateQueueItem(itemID, in: queueID, title: item.title, notes: item.notes ?? "", steps: steps)
        }
    }

    private static func step(_ title: String, in steps: [TaskStep]) throws -> TaskStep {
        try #require(steps.first { $0.title == title }, "Step '\(title)' not found")
    }

    private static func registerEditing(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"I add the steps "([^"]+)" to "# + owner) { world, captures in
            var (target, steps) = try resolve(captures[1], captures[2], in: world)
            steps.appendStepTitles(captures[0].components(separatedBy: ","))
            try save(steps, to: target, in: world)
        }
        try registry.register(#"I split step "([^"]+)" of "# + owner + #" into "([^"]+)""#) { world, captures in
            var (target, steps) = try resolve(captures[1], captures[2], in: world)
            let parent = try step(captures[0], in: steps)
            steps.appendStepTitles(captures[3].components(separatedBy: ","), under: parent.id)
            try save(steps, to: target, in: world)
        }
        try registry.register(#"I write the notes "([^"]+)" on step "([^"]+)" of "# + owner) { world, captures in
            var (target, steps) = try resolve(captures[2], captures[3], in: world)
            steps.editStepNotes(try step(captures[1], in: steps).id, notes: captures[0])
            try save(steps, to: target, in: world)
        }
        try registry.register(#"I indent step "([^"]+)" of "# + owner) { world, captures in
            var (target, steps) = try resolve(captures[1], captures[2], in: world)
            let indented = steps.indentStep(try step(captures[0], in: steps).id)
            try #require(indented, "Step '\(captures[0])' has no step above it")
            try save(steps, to: target, in: world)
        }
        try registry.register(#"I outdent step "([^"]+)" of "# + owner) { world, captures in
            var (target, steps) = try resolve(captures[1], captures[2], in: world)
            let outdented = steps.outdentStep(try step(captures[0], in: steps).id)
            try #require(outdented, "Step '\(captures[0])' is already a top-level step")
            try save(steps, to: target, in: world)
        }
        try registry.register(#"I delete step "([^"]+)" of "# + owner) { world, captures in
            var (target, steps) = try resolve(captures[1], captures[2], in: world)
            steps.deleteStep(try step(captures[0], in: steps).id)
            try save(steps, to: target, in: world)
        }
        try registry.register(#"a stored task "([^"]+)" with a step "([^"]+)" saved before nested steps"#) { world, captures in
            let payload = """
            {"tasks":[{"id":"\(UUID().uuidString)","title":"\(captures[0])","createdAt":1,
            "steps":[{"id":"\(UUID().uuidString)","title":"\(captures[1])","isDone":false,"order":0}]}]}
            """
            try world.store.save(JSONDecoder().decode(FocusStoreSnapshot.self, from: Data(payload.utf8)))
        }
    }

    private static func registerChecking(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"I (check|uncheck) step "([^"]+)" of "# + owner) { world, captures in
            var (target, steps) = try resolve(captures[2], captures[3], in: world)
            let id = try step(captures[1], in: steps).id
            if captures[0] == "check" {
                world.lastStepCheckAskedToComplete = world.engine.checkStep(id, in: target, offersUndo: false)
            } else {
                steps.uncheckStep(id)
                try save(steps, to: target, in: world)
            }
        }
        try registry.register("I check the current step of " + owner + " from the timer") { world, captures in
            let (target, steps) = try resolve(captures[0], captures[1], in: world)
            let current = try #require(steps.currentStep)
            world.lastStepCheckAskedToComplete = world.engine.checkStep(current.id, in: target, offersUndo: true)
            world.clock.advance(by: 1)
            world.engine.tick()
        }
        try registry.register(#"the timer undo names "([^"]+)" and its parent "([^"]+)""#) { world, captures in
            let notice = try #require(world.engine.pendingStepUndo)
            #expect(notice.title == captures[0])
            #expect(notice.autoCheckedTitle == captures[1])
        }
    }

    private static func registerAssertions(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"steps "([^"]+)" of "# + owner + " are (checked|unchecked)") { world, captures in
            let (_, steps) = try resolve(captures[1], captures[2], in: world)
            for title in captures[0].components(separatedBy: ",") {
                let found = try step(title, in: steps)
                #expect(found.isDone == (captures[3] == "checked"))
            }
        }
        try registry.register(#"the current step of "# + owner + #" is "([^"]+)" under "([^"]+)""#) { world, captures in
            let (_, steps) = try resolve(captures[0], captures[1], in: world)
            let current = try #require(steps.currentStep)
            #expect(current.title == captures[2])
            #expect(steps.ancestors(of: current.id).map(\.title) == captures[3].components(separatedBy: " > "))
        }
        try registry.register(#"queue item "([^"]+)" shows next step "([^"]+)" with (\d+) of (\d+) done"#) { world, captures in
            let item = try #require(world.engine.queues.flatMap(\.items).first { $0.title == captures[0] })
            #expect(item.nextStep?.title == captures[1])
            #expect(item.stepProgress == StepProgress(done: Int(captures[2]) ?? -1, total: Int(captures[3]) ?? -1))
        }
        try registry.register(#"step "([^"]+)" of "# + owner + #" has the notes "([^"]+)""#) { world, captures in
            let (_, steps) = try resolve(captures[1], captures[2], in: world)
            let found = try step(captures[0], in: steps)
            #expect(found.notes == captures[3])
        }
        try registry.register(#"step "([^"]+)" of "# + owner + " has no notes and no child steps") { world, captures in
            let (_, steps) = try resolve(captures[1], captures[2], in: world)
            let found = try step(captures[0], in: steps)
            #expect(found.notes.isEmpty)
            #expect(found.parentID == nil)
            #expect(steps.children(of: found.id).isEmpty)
        }
        try registry.register(#"task "([^"]+)" has (\d+) steps? at every depth"#) { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(task.steps.count == Int(captures[1]))
        }
        try registry.register(
            #"the open repeat keeps step "([^"]+)" under "([^"]+)" with every step unchecked"#
        ) { world, captures in
            let successor = try #require(world.engine.incompleteTasks.first)
            let child = try step(captures[0], in: successor.steps)
            #expect(successor.steps.ancestors(of: child.id).map(\.title) == [captures[1]])
            #expect(successor.steps.allSatisfy { !$0.isDone })
            #expect(successor.id != world.originalRecurringTaskID)
        }
        try registry.register(
            #"the widget shows next step "([^"]+)" with (\d+) of (\d+) done"#
        ) { world, captures in
            let checklist = try #require(world.engine.taskWidgetSnapshot().tasks.first?.checklist)
            #expect(checklist.next?.title == captures[0])
            #expect(checklist.done == Int(captures[1]))
            #expect(checklist.total == Int(captures[2]))
        }
    }

    private static func registerQueueItemCompletion(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"checking it asked to complete queue item "([^"]+)""#) { world, _ in
            #expect(world.lastStepCheckAskedToComplete)
        }
        try registry.register(#"queue item "([^"]+)" is open with every top-level step done"#) { world, captures in
            let item = try #require(world.engine.queues.flatMap(\.items).first { $0.title == captures[0] })
            #expect(!item.isCompleted)
            #expect(item.nextStep == nil)
            #expect(item.hasDoneAllSteps)
        }
        try registry.register(#"I confirm completing queue item "([^"]+)""#) { world, captures in
            let (target, _) = try resolve("queue item", captures[0], in: world)
            #expect(world.engine.completeWithDoneSteps(target))
        }
        try registry.register(#"queue item "([^"]+)" is completed"#) { world, captures in
            let item = try #require(world.engine.queues.flatMap(\.items).first { $0.title == captures[0] })
            #expect(item.isCompleted)
        }
    }
}
