import Foundation
import Testing
@testable import YishiCore

@MainActor
enum TaskEditorBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the task form is open on \"([^\"]+)\"") { world, captures in
            world.openedTask = world.engine.addTask(title: captures[0])
        }
        try registry.register("\"([^\"]+)\" is dragged to the bottom of the radar") { world, captures in
            let task = try world.task(titled: captures[0])
            world.engine.updateImportance(for: task.id, importanceScore: 0)
        }
        try registry.register("I rename the task to \"([^\"]+)\" in the form and save") { world, captures in
            let opened = try #require(world.openedTask)
            var draft = TaskDraft(opened, calendar: .current)
            draft.title = captures[0]
            world.engine.updateTask(opened.id, from: opened, to: draft)
        }
        try registry.register("\"([^\"]+)\" is still at the bottom of the radar") { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(task.importanceScore == 0)
        }
        try registry.register("the queue item editor is open on \"([^\"]+)\"") { world, captures in
            let queue = world.engine.addQueue(
                name: "Reading", cadence: .daily(targetMinutes: 30), firstItemTitle: captures[0]
            )
            world.openedQueueItem = try #require(queue?.items.first)
        }
        try registry.register("the notes \"([^\"]+)\" arrive for the queue item") { world, captures in
            let item = try #require(world.openedQueueItem)
            let queue = try world.queue(named: "Reading")
            world.engine.updateQueueItem(item.id, in: queue.id, title: item.title, notes: captures[0])
        }
        try registry.register("I rename the queue item to \"([^\"]+)\" in the editor and save") { world, captures in
            let opened = try #require(world.openedQueueItem)
            world.engine.updateQueueItem(
                in: try world.queue(named: "Reading").id, from: opened,
                to: QueueItemDraft(title: captures[0], notes: opened.notes ?? "", steps: opened.steps)
            )
        }
        try registry.register("the queue item \"([^\"]+)\" has the notes \"([^\"]+)\"") { world, captures in
            let item = try world.queue(named: "Reading").items.first
            #expect(item?.title == captures[0])
            #expect(item?.notes == captures[1])
        }
    }
}
