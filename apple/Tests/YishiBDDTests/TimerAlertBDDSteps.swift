import Foundation
import Testing
import YishiCore
@testable import YishiUI

@MainActor
enum TimerAlertBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I mark \"([^\"]+)\" complete from its reminder") { world, captures in
            world.engine.completeReminderTask(try world.task(titled: captures[0]).id)
        }
        try registry.register("\"([^\"]+)\" was completed ([0-9]+) minutes after the start") { world, captures in
            let start = try #require(world.engine.sessions.first?.startedAt)
            let completedAt = try #require(try world.task(titled: captures[0]).completedAt)
            #expect(completedAt.timeIntervalSince(start) == Double(captures[1]).map { $0 * 60 })
        }
        try registry.register("Time's Up Alerts are enabled") { world, _ in
            #expect(world.engine.settings.timerAlertsEnabled)
        }
        try registerTimerSteps(on: registry)
        try registerAlertSteps(on: registry)
        try registerAcknowledgmentSteps(on: registry)
    }

    private static func registerAcknowledgmentSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the break reaches its deadline") { world, _ in
            world.clock.advance(by: 60)
            world.engine.tick()
        }
        try registry.register("the timer acknowledgment has not changed since focus started") { world, _ in
            #expect(world.engine.timerAlertsAcknowledgedThrough == YishiBDDWorld.referenceDate)
        }
        let actions = "(start a break|start next focus|skip the break|complete the task|stop the timer)"
        try registry.register("I \(actions) after the focus deadline") { world, args in
            world.clock.advance(by: 150)
            world.engine.tick()
            switch args[0] {
            case "start a break": world.engine.logAndStartBreak()
            case "start next focus": world.engine.logAndContinueFocus()
            case "skip the break":
                world.engine.logAndStartBreak()
                world.clock.advance(by: 10)
                world.engine.skipBreak()
            case "complete the task": world.engine.completeTask(try #require(world.engine.activeSession?.taskID))
            default: world.engine.stopFocusSession()
            }
        }
        try registry.register("timer alerts through that action are acknowledged") { world, _ in
            #expect(world.engine.timerAlertsAcknowledgedThrough == world.clock.now())
        }
        try registerUnrelatedCompletionSteps(on: registry)
    }

    private static func registerUnrelatedCompletionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let taskCompletion = "I complete an unrelated task from (a reminder|the widget) after the focus deadline"
        try registry.register(taskCompletion) { world, args in
            let otherTask = try #require(world.engine.addTask(title: "Review", select: false))
            world.clock.advance(by: 150)
            world.engine.tick()
            if args[0] == "the widget" {
                world.engine.completeWidgetTask(otherTask.id)
            } else {
                world.engine.completeTask(otherTask.id)
            }
            #expect(world.engine.tasks.first { $0.id == otherTask.id }?.isCompleted == true)
        }
        try registry.register("I complete an unrelated queue item after the focus deadline") { world, _ in
            let queue = try #require(world.engine.addQueue(
                name: "Reading", cadence: .weekly(targetMinutes: 60), firstItemTitle: "Review"
            ))
            let item = try #require(queue.headItem)
            world.clock.advance(by: 150)
            world.engine.tick()
            #expect(world.engine.completeQueueItem(item.id, in: queue.id)?.isCompleted == true)
        }
        try registry.register("I complete the break task from the timer thirty seconds later") { world, _ in
            world.clock.advance(by: 30)
            #expect(world.engine.completeFocusedTask()?.isCompleted == true)
        }
        try registry.register("a two-minute queue timer with automatic break is running") { world, _ in
            world.engine.settings = FocusSettings(focusMinutes: 2, breakMinutes: 1, endBehavior: .automaticBreak)
            let queue = try #require(world.engine.addQueue(
                name: "Reading", cadence: .weekly(targetMinutes: 60), firstItemTitle: "Draft"
            ))
            let item = try #require(queue.headItem)
            #expect(world.engine.openTimer(for: .queueItem(queueID: queue.id, itemID: item.id)) == .opened)
            world.engine.startFocus()
        }
        try registry.register("I complete the break queue item thirty seconds later") { world, _ in
            world.clock.advance(by: 30)
            let target = try #require(world.engine.breakContext?.target)
            guard case let .queueItem(queueID, itemID) = target else {
                Issue.record("Expected the break to retain the queue item")
                return
            }
            #expect(world.engine.completeQueueItem(itemID, in: queueID)?.isCompleted == true)
        }
    }

    private static func registerTimerSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a two-minute task timer with (automatic break|keep counting) is running") { world, args in
            world.engine.settings = FocusSettings(
                focusMinutes: 2, breakMinutes: 1, endBehavior: args[0] == "automatic break" ? .automaticBreak : .keepCounting
            )
            let task = try #require(world.engine.addTask(title: "Draft"))
            world.engine.openTimer(for: .task(task.id))
            world.engine.startFocus()
        }
        try registry.register("a task timer with its dial set to three minutes is ready") { world, _ in
            let task = try #require(world.engine.addTask(title: "Draft"))
            world.engine.openTimer(for: .task(task.id))
            world.engine.selectDuration(minutes: 3)
        }
        try registry.register("I start the alert test timer") { world, _ in world.engine.startFocus() }
        try registry.register("I pause the timer at second 30") { world, _ in
            world.clock.advance(by: 30)
            world.engine.pauseFocus()
        }
        try registry.register("I resume the timer at second 90") { world, _ in
            world.clock.advance(by: 60)
            world.engine.resumeFocus()
        }
        try registry.register("I end the timer early by (stopping|completing)") { world, args in
            world.clock.advance(by: 15)
            if args[0] == "stopping" {
                world.engine.stopFocusSession()
            } else {
                world.engine.completeTask(try #require(world.engine.activeSession?.taskID))
            }
        }
        try registry.register("I reopen the same timer with a three-minute dial") { world, _ in
            let task = try world.task(titled: "Draft")
            world.engine.openTimer(for: .task(task.id))
            world.engine.selectDuration(minutes: 3)
        }
        try registry.register("I reopen the alert test engine") { world, _ in world.reloadEngineFromStore() }
        try registry.register("I replace the running task timer") { world, _ in
            let task = try #require(world.engine.addTask(title: "Review", select: false))
            #expect(world.engine.openTimer(for: .task(task.id), replacingActive: true) == .opened)
        }
        try registry.register("I change the running timer's selected task") { world, _ in
            let task = try #require(world.engine.addTask(title: "Review", select: false))
            world.engine.selectTask(task.id)
        }
        try registry.register("the timer enters its break at second 120") { world, _ in
            world.clock.advance(by: 120)
            world.engine.tick()
        }
        try registry.register("I skip the break for the alert test") { world, _ in world.engine.skipBreak() }
        try registry.register("I start a manual break after 30 seconds of flow overtime") { world, _ in
            world.clock.advance(by: 150)
            world.engine.tick()
            world.engine.logAndStartBreak()
        }
    }

    private static func registerAlertSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I turn Time's Up Alerts (off|on)") { world, args in
            world.engine.settings.timerAlertsEnabled = args[0] == "on"
        }
        try registry.register(#"the (focus|break) alert is due at second ([0-9]+)"#) { world, args in
            let kind: TimerAlertRequest.Kind = args[0] == "focus" ? .focusEnd : .breakEnd
            let seconds = try #require(Double(args[1]))
            let alert = try #require(world.engine.timerAlertChanges(pending: [:]).schedule.first { $0.kind == kind })
            #expect(alert.fireDate == YishiBDDWorld.referenceDate.addingTimeInterval(seconds))
            #expect(alert.taskTitle == "Draft")
        }
        try registry.register("the (focus|break) alert is Time Sensitive") { world, args in
            let kind: TimerAlertRequest.Kind = args[0] == "focus" ? .focusEnd : .breakEnd
            let alert = try #require(world.engine.timerAlertChanges(pending: [:]).schedule.first { $0.kind == kind })
            #expect(TaskReminderCoordinator.notification(for: alert, delay: 60).content.interruptionLevel == .timeSensitive)
        }
        try registry.register("no (focus|break) alert is due") { world, args in
            let kind: TimerAlertRequest.Kind = args[0] == "focus" ? .focusEnd : .breakEnd
            #expect(!world.engine.timerAlertChanges(pending: [:]).schedule.contains { $0.kind == kind })
        }
        try registry.register("I reconcile pending timer alerts") { world, _ in
            world.pendingTimerAlerts = Dictionary(uniqueKeysWithValues: world.engine.timerAlertChanges(pending: [:])
                .schedule.map { ($0.id, $0) })
        }
        try registry.register("all pending timer alerts are cancelled") { world, _ in
            let changes = world.engine.timerAlertChanges(pending: world.pendingTimerAlerts)
            #expect(!world.pendingTimerAlerts.isEmpty)
            #expect(Set(changes.cancel) == Set(world.pendingTimerAlerts.keys))
            #expect(changes.schedule.isEmpty)
        }
        try registry.register("the previous session's pending alert identifiers are cancelled") { world, _ in
            let changes = world.engine.timerAlertChanges(pending: world.pendingTimerAlerts)
            #expect(Set(changes.cancel) == Set(world.pendingTimerAlerts.keys))
            #expect(changes.schedule.count == 2)
        }
        try registry.register("the focus alert keeps its original identifier") { world, _ in
            let alert = try #require(world.engine.timerAlertChanges(pending: world.pendingTimerAlerts)
                .schedule.first { $0.kind == .focusEnd })
            #expect(world.pendingTimerAlerts[alert.id]?.kind == .focusEnd)
        }
        try registry.register("the replacement focus alert uses the new task title") { world, _ in
            let changes = world.engine.timerAlertChanges(pending: world.pendingTimerAlerts)
            #expect(changes.schedule.map(\.taskTitle) == ["Review"])
            #expect(changes.cancel.isEmpty)
        }
        try registry.register("the pending timer alerts need no changes") { world, _ in
            let changes = world.engine.timerAlertChanges(pending: world.pendingTimerAlerts)
            #expect(changes.schedule.isEmpty)
            #expect(changes.cancel.isEmpty)
        }
    }
}
