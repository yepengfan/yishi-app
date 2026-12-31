import Foundation
import Testing
@testable import YishiCore
@testable import YishiUI
@testable import YishiUI

@MainActor
enum BudgetedQueueBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registerOptionalBudgetSteps(on: registry)
        try registerNameAndColorSteps(on: registry)
        try registerCreationSteps(on: registry)
        try registerActionSteps(on: registry)
        try registerItemDetailSteps(on: registry)
        try registerAssertionSteps(on: registry)
    }

    private static func registerOptionalBudgetSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I create an unbudgeted queue \"([^\"]+)\" with first item \"([^\"]+)\"") { world, captures in
            let queue = world.engine.addQueue(
                name: captures[0], cadence: .weekly(targetMinutes: 180), firstItemTitle: captures[1], hasBudget: false
            )
            #expect(queue?.hasBudget == false)
        }

        try registry.register("I (disable|restore) the budget of queue \"([^\"]+)\"") { world, captures in
            let queue = try world.queue(named: captures[1])
            world.engine.updateQueue(queue.id, hasBudget: captures[0] == "restore")
        }

        try registry.register(
            "queue \"([^\"]+)\" should have no budget and (\\d+) minutes focused this week"
        ) { world, captures in
            let evaluation = try world.queueEvaluation(named: captures[0])
            #expect(!evaluation.queue.hasBudget)
            #expect(!evaluation.isBudgetMet)
            #expect(evaluation.weeklySpentMinutes == Int(captures[1]))
        }

        try registry.register("queue \"([^\"]+)\" should have a (\\d+) minute weekly budget") { world, captures in
            let queue = try world.queue(named: captures[0])
            #expect(queue.hasBudget)
            #expect(!queue.cadence.isDaily)
            #expect(queue.cadence.targetMinutes == Int(captures[1]))
        }
    }

    private static func registerNameAndColorSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(
            "I give queue \"([^\"]+)\" the name \"([^\"]+)\" and the color \"([a-z]+)\""
        ) { world, captures in
            let queue = try world.queue(named: captures[0])
            world.engine.updateQueue(
                queue.id, name: captures[1], accent: QueueAccentToken(rawValue: captures[2])
            )
        }

        try registry.register("queue \"([^\"]+)\" should have the color \"([a-z]+)\"") { world, captures in
            let queue = try world.queue(named: captures[0])
            #expect(queue.accent.rawValue == captures[1])
        }

        try registry.register(
            "the timer should run on queue \"([^\"]+)\" with (\\d+) minutes elapsed"
        ) { world, captures in
            let queue = try world.queue(named: captures[0])
            let session = try #require(world.engine.activeSession)
            #expect(session.queueID == queue.id)
            #expect(session.queueName == queue.name)
            #expect(session.elapsedActiveSeconds(at: world.engine.currentDate) == Double(captures[1]).map { $0 * 60 })
        }
    }

    private static func registerCreationSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(
            "I create a (weekly|daily) queue \"([^\"]+)\" with target (\\d+) minutes and first item \"([^\"]+)\""
        ) { world, captures in
            let cadence: BudgetCadence = captures[0] == "daily"
                ? .daily(targetMinutes: Int(captures[2]) ?? 25)
                : .weekly(targetMinutes: Int(captures[2]) ?? 120)
            let created = world.engine.addQueue(
                name: captures[1],
                cadence: cadence,
                firstItemTitle: captures[3]
            )
            #expect(created != nil)
        }

        try registry.register("I append item \"([^\"]+)\" to queue \"([^\"]+)\"") { world, captures in
            let queue = try world.queue(named: captures[1])
            let item = world.engine.appendQueueItem(to: queue.id, title: captures[0])
            #expect(item != nil)
        }
    }

    private static func registerActionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I launch focus on queue \"([^\"]+)\"") { world, captures in
            let queue = try world.queue(named: captures[0])
            world.engine.launchFocus(onQueueID: queue.id)
        }

        try registry.register("I complete the head item of queue \"([^\"]+)\"") { world, captures in
            let queue = try world.queue(named: captures[0])
            let completed = world.engine.completeQueueHeadItem(in: queue.id)
            #expect(completed != nil)
        }

        try registry.register("I undo the pending queue item completion") { world, _ in
            let restored = world.engine.undoPendingQueueItemCompletion()
            #expect(restored != nil)
        }

        try registry.register("I reload the Pomodoro engine from storage") { world, _ in
            world.reloadEngineFromStore()
        }
    }

    private static func registerAssertionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(
            "the weekly queue budget summary should have target (\\d+) minutes and spent (\\d+) minutes"
        ) { world, captures in
            let summary = world.engine.weeklyQueueSummary()
            #expect(summary.totalWeeklyTargetMinutes == (Int(captures[0]) ?? -1))
            #expect(summary.totalWeeklySpentMinutes == (Int(captures[1]) ?? -1))
        }

        try registry.register("the card of queue \"([^\"]+)\" should read \"([^\"]+)\"") { world, captures in
            let evaluation = try #require(world.engine.queueEvaluations().first { $0.queue.name == captures[0] })
            #expect(QueueFormatting.cardStatText(for: evaluation) == captures[1])
        }

        try registry.register("queue \"([^\"]+)\" should have weekly equivalent target (\\d+) minutes") { world, captures in
            let queue = try world.queue(named: captures[0])
            #expect(queue.cadence.weeklyEquivalentMinutes == (Int(captures[1]) ?? -1))
        }

        try registry.register(
            "queue \"([^\"]+)\" should have cycle spent (\\d+) minutes and remaining (\\d+) minutes"
        ) { world, captures in
            let evaluation = try world.queueEvaluation(named: captures[0])
            #expect(evaluation.cycleSpentMinutes == (Int(captures[1]) ?? -1))
            #expect(evaluation.remainingCycleMinutes == (Int(captures[2]) ?? -1))
        }

        try registry.register(
            "queue \"([^\"]+)\" head item should still be \"([^\"]+)\" with (\\d+) spent minutes"
        ) { world, captures in
            let queue = try world.queue(named: captures[0])
            #expect(queue.headItem?.title == captures[1])
            #expect(queue.headItem?.roundedSpentMinutes == (Int(captures[2]) ?? -1))
        }

        try registry.register("queue \"([^\"]+)\" should not be budget met") { world, captures in
            let evaluation = try world.queueEvaluation(named: captures[0])
            #expect(!evaluation.isBudgetMet)
        }

        try registry.register("queue \"([^\"]+)\" should be budget met") { world, captures in
            let evaluation = try world.queueEvaluation(named: captures[0])
            #expect(evaluation.isBudgetMet)
        }

        try registry.register("the pending queue item undo should be for \"([^\"]+)\"") { world, captures in
            #expect(world.engine.pendingQueueItemUndo?.itemTitle == captures[0])
        }

        try registry.register("the pending queue item undo should be empty") { world, _ in
            #expect(world.engine.pendingQueueItemUndo == nil)
        }

        try registry.register(
            "soft planning candidates with (\\d+) free minutes should be \"([^\"]+)\""
        ) { world, captures in
            let freeMinutes = Int(captures[0]) ?? 0
            let expected = captures[1]
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
            let actual = world.engine
                .planningQueueCandidates(todayFreeMinutes: freeMinutes, maxCount: 2)
                .map(\.queue.name)
            #expect(actual == expected)
        }

        try registry.register("soft planning candidates with (\\d+) free minutes should be empty") { world, captures in
            let freeMinutes = Int(captures[0]) ?? 0
            let actual = world.engine.planningQueueCandidates(todayFreeMinutes: freeMinutes, maxCount: 2)
            #expect(actual.isEmpty)
        }

        try registry.register("the active ranked plan should contain (\\d+) task") { world, captures in
            let expected = Int(captures[0]) ?? -1
            #expect(world.engine.rankedPlan().count == expected)
        }
    }

    private static func registerItemDetailSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I move item \"([^\"]+)\" to the top of queue \"([^\"]+)\"") { world, captures in
            let queue = try world.queue(named: captures[1])
            let index = try #require(queue.openItems.firstIndex { $0.title == captures[0] })
            world.engine.moveOpenQueueItems(in: queue.id, fromOffsets: IndexSet(integer: index), toOffset: 0)
        }
        try registry.register(
            "I save item \"([^\"]+)\" in queue \"([^\"]+)\" as \"([^\"]+)\" with notes \"([^\"]+)\""
        ) { world, captures in
            let queue = try world.queue(named: captures[1])
            let item = try #require(queue.openItems.first { $0.title == captures[0] })
            world.engine.updateQueueItem(item.id, in: queue.id, title: captures[2], notes: captures[3])
        }
        try registry.register(
            "item \"([^\"]+)\" in queue \"([^\"]+)\" should have notes \"([^\"]+)\""
        ) { world, captures in
            let queue = try world.queue(named: captures[1])
            let item = try #require(queue.openItems.first { $0.title == captures[0] })
            #expect(item.notes == captures[2])
        }
        try registry.register("I try to delete item \"([^\"]+)\" from queue \"([^\"]+)\"") { world, captures in
            let queue = try world.queue(named: captures[1])
            let item = try #require(queue.openItems.first { $0.title == captures[0] })
            world.engine.deleteQueueItem(item.id, in: queue.id)
        }
        try registry.register("queue \"([^\"]+)\" should contain only the open item \"([^\"]+)\"") { world, captures in
            let queue = try world.queue(named: captures[0])
            #expect(queue.openItems.map(\.title) == [captures[1]])
        }
    }
}
