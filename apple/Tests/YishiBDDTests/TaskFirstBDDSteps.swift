import Foundation
import SwiftUI
import Testing
import YishiCore
import YishiSync
@testable import YishiUI

@MainActor
enum TaskFirstBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registerTimerSteps(on: registry)
        try registerSwipeSteps(on: registry)
        try registerSwitchSteps(on: registry)
        try registerMiniTimerSteps(on: registry)
        try registerDotOrderSteps(on: registry)
        try registerEffortPopoverSteps(on: registry)
        try registerCompactRingSteps(on: registry)
        try registerRunningRowSteps(on: registry)
        try registerReminderSteps(on: registry)
    }

    private static func registerCompactRingSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I pause the compact timer for ([0-9]+) seconds") { world, captures in
            world.engine.pauseFocus()
            world.clock.advance(by: try #require(Double(captures[0])))
        }
        try registry.register("I resume the compact timer and ([0-9]+) seconds pass") { world, captures in
            world.engine.resumeFocus()
            world.clock.advance(by: try #require(Double(captures[0])))
        }
        try registry.register("([0-9]+) timer seconds pass") { world, captures in
            world.clock.advance(by: try #require(Double(captures[0])))
        }
        try registry.register("the compact timer ring is ([0-9]+) percent full and (terracotta|slate)") { world, captures in
            let ring = CompactTimerRingState(engine: world.engine, now: world.clock.now())
            let percent = try #require(Double(captures[0]))
            #expect(ring.fraction == percent / 100)
            #expect(ring.accent == (captures[1] == "slate" ? .slate : .terracotta))
        }
        try registry.register("the compact timer ring is dimmed") { world, _ in
            #expect(CompactTimerRingState(engine: world.engine, now: world.clock.now()).opacity < 1)
        }
        try registry.register("the compact timer ring breathes only with motion enabled") { world, _ in
            let ring = CompactTimerRingState(engine: world.engine, now: world.clock.now())
            #expect(ring.breathes(reduceMotion: false))
            #expect(!ring.breathes(reduceMotion: true))
        }
    }

    private static func registerTimerSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let historyStep = #"a task named "([^"]+)" with ([0-9]+) estimated minutes and ([0-9]+) minutes already recorded"#
        try registry.register(historyStep) { world, captures in
            let task = try #require(world.engine.addTask(title: captures[0], userOverrideMinutes: Int(captures[1])))
            let minutes = try #require(Double(captures[2]))
            let settings = world.engine.settings
            world.engine.settings = FocusSettings(endBehavior: .keepCounting)
            defer { world.engine.settings = settings }
            world.engine.launchFocus(on: task.id)
            world.clock.advance(by: minutes * 60)
            world.engine.stopFocusSession()
        }
        try registry.register(#"a task named "([^"]+)" with no estimate"#) { world, captures in
            _ = world.engine.addTask(title: captures[0])
        }
        try registry.register(#"I open the timer from the "([^"]+)" row"#) { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.openTimer(for: .task(task.id)) == .opened)
        }
        try registry.register(#"the dial shows ([0-9]+) minutes and has not started"#) { world, captures in
            #expect(world.engine.timerDraft?.durationMinutes == Int(captures[0]))
            #expect(world.engine.activeSession == nil)
        }
        try registry.register("I turn the dial to ([0-9]+) minutes") { world, captures in
            world.engine.selectDuration(minutes: try #require(Int(captures[0])))
        }
        try registry.register("I collapse the unstarted timer") { world, _ in
            world.engine.discardUnstartedTimer()
        }
        try registry.register("there is no timer draft or active session and only the earlier session is recorded") { world, _ in
            #expect(world.engine.timerDraft == nil)
            #expect(world.engine.activeSession == nil)
            #expect(world.engine.sessions.count == 1)
        }
        try registry.register("I start and pause the timer after ([0-9]+) seconds") { world, captures in
            world.engine.startFocus()
            world.clock.advance(by: try #require(Double(captures[0])))
            world.engine.pauseFocus()
        }
        try registry.register(#"I request the timer for "([^"]+)""#) { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.openTimer(for: .task(task.id)) == .requiresConfirmation)
        }
        try registry.register(#"switching requires confirmation and "([^"]+)" stays paused"#) { world, captures in
            #expect(world.engine.phase == .paused)
            #expect(world.engine.activeSession?.taskTitle == captures[0])
        }
        try registry.register(#"I confirm the switch to "([^"]+)""#) { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.startTimer(for: .task(task.id), replacingActive: true) == .opened)
        }
        try registry.register("the last session has ([0-9]+) recorded seconds") { world, captures in
            #expect(world.engine.sessions.last?.actualSeconds == Double(captures[0]))
        }
        try registry.register("I start the timer and stop it after ([0-9]+) seconds") { world, captures in
            world.engine.startFocus()
            world.clock.advance(by: try #require(Double(captures[0])))
            world.engine.stopFocusSession()
        }
        let partialStep = #"the "([^"]+)" row shows one solid dot, a ([0-9]+)-minute partial dot, and one dashed dot"#
        try registry.register(partialStep) { world, captures in
            let task = try world.task(titled: captures[0])
            let pips = world.engine.effortPips(for: task)
            let minutes = try #require(Double(captures[1]))
            #expect(pips.map(\.kind) == [.completed, .partial(actualSeconds: minutes * 60), .remaining])
        }
    }

    private static func registerSwipeSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let swipeStep = "I swipe the timer page down ([0-9]+) points at ([0-9]+) points per second"
        try registry.register(swipeStep) { world, captures in
            let distance = try #require(Double(captures[0])), speed = try #require(Double(captures[1]))
            var swipe = MissedSwipeDown(from: .zero, at: 0)
            for share in [0.25, 0.5, 0.75, 1] {
                swipe.move(to: CGPoint(x: 0, y: distance * share), at: distance * share / speed)
            }
            world.timerPageIsOpen = !swipe.closesPage
            if swipe.closesPage { world.engine.discardUnstartedTimer() }
        }
        try registry.register("the timer page (closes|stays open)") { world, captures in
            #expect(world.timerPageIsOpen == (captures[0] == "stays open"))
        }
    }

    private static func registerSwitchSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"the switch question for "([^"]+)" says "([^"]+)""#) { world, captures in
            let task = try world.task(titled: captures[0])
            let question = try #require(TimerSwitchQuestion(engine: world.engine, target: .task(task.id)))
            #expect(question.title(locale: Locale(identifier: "en")) == "Switch to “\(captures[0])”?")
            #expect(question.message(locale: Locale(identifier: "en")) == captures[1])
        }
    }

    private static func registerDotOrderSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        func run(_ minutes: Double, on title: String, in world: YishiBDDWorld) throws {
            world.engine.launchFocus(on: try world.task(titled: title).id)
            world.clock.advance(by: minutes * 60)
            world.engine.stopFocusSession()
            world.engine.skipBreak()
        }
        func names(_ pips: [EffortPip]) -> String {
            let names = pips.map { pip in
                switch pip.kind {
                case .completed: "completed"
                case .partial: "partial"
                case .active: "running"
                case .remaining: "remaining"
                }
            }
            return names.reduce(into: [(name: String, count: Int)]()) { runs, name in
                if runs.last?.name == name { runs[runs.count - 1].count += 1 } else { runs.append((name, 1)) }
            }.map { "\($0.count) \($0.name)" }.joined(separator: ", ")
        }
        try registry.register(#"I complete ([0-9]+) more focus blocks? on "([^"]+)""#) { world, captures in
            for _ in 0..<(try #require(Int(captures[0]))) { try run(25, on: captures[1], in: world) }
        }
        try registry.register(#"I stop a focus block on "([^"]+)" after ([0-9]+) minutes"#) { world, captures in
            try run(try #require(Double(captures[1])), on: captures[0], in: world)
        }
        try registry.register(#"I start another focus block on "([^"]+)""#) { world, captures in
            world.engine.launchFocus(on: try world.task(titled: captures[0]).id)
        }
        try registry.register(#"the dots for "([^"]+)" are "([^"]+)""#) { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(names(world.engine.effortPips(for: task)) == captures[1])
        }
        let activityStep = #"the Live Activity dots for "([^"]+)" are "([^"]+)" followed by an ellipsis"#
        try registry.register(activityStep) { world, captures in
            let snapshot = try #require(world.engine.liveActivitySnapshot())
            let task = try world.task(titled: captures[0])
            #expect(snapshot.target == .task(task.id))
            #expect(names(snapshot.effortPips) == captures[1])
            #expect(snapshot.hasMoreEffortDots)
        }
    }

    private static func registerEffortPopoverSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"the timer page sets up the effort popover for "([^"]+)""#) { world, captures in
            let task = try world.task(titled: captures[0])
            world.effortPopover = EffortPopover(
                engine: world.engine, task: task, overrideNow: nil, isPresented: .constant(false)
            )
        }
        let summaryStep = "the same effort popover shows ([0-9]+) minutes and ([0-9]+) sessions?"
        try registry.register(summaryStep) { world, captures in
            let summary = try #require(world.effortPopover).summary
            #expect(summary.actualMinutes == Double(captures[0]))
            #expect(summary.completedCount == Int(captures[1]))
        }
    }

    private static func registerMiniTimerSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the mini timer is unavailable") { world, _ in
            #expect(world.engine.presentedTimerTarget == nil)
        }
        try registry.register("I start the timer and collapse it after ([0-9]+) seconds") { world, captures in
            world.engine.startFocus()
            world.clock.advance(by: try #require(Double(captures[0])))
            world.engine.discardUnstartedTimer()
        }
        let remainingStep = #"the mini timer still shows ([0-9]+) minutes left for "([^"]+)""#
        try registry.register(remainingStep) { world, captures in
            let task = try world.task(titled: captures[1])
            #expect(world.engine.presentedTimerTarget == .task(task.id))
            #expect(world.engine.phase == .focusing)
            #expect(ceil(world.engine.remainingFocusSeconds() / 60) == Double(captures[0]))
        }
        try registry.register("I reopen it from the mini timer") { world, _ in
            let target = try #require(world.engine.presentedTimerTarget)
            #expect(world.engine.openTimer(for: target) == .opened)
        }
        let runningRowStep = #"the "([^"]+)" card shows an active effort pip and stays at the top of the priority order"#
        try registry.register(runningRowStep) { world, captures in
            let task = try world.task(titled: captures[0])
            #expect(world.engine.rankedPlan().first?.id == task.id)
            #expect(world.engine.effortPips(for: task).contains { $0.kind == .active })
        }
        try registry.register("I stop the active timer") { world, _ in
            world.engine.stopFocusSession()
        }
    }

    private static func registerRunningRowSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let statusStep = #"the running row says "(In progress|Paused)" beside a countdown "#
            + "(dimmed in light and )?at full strength in (?:light and )?dark"
        try registry.register(statusStep) { world, captures in
            let phase = world.engine.effectivePhase(at: world.clock.now())
            let status = captures[0] == "Paused" ? Text("Paused", bundle: .module) : Text("In progress", bundle: .module)
            #expect(CompactTimerStyle.status(for: phase) == status)
            #expect((CompactTimerStyle.countdownOpacity(for: phase, in: .light) < 1) == !captures[1].isEmpty)
            #expect(CompactTimerStyle.countdownOpacity(for: phase, in: .dark) == 1)
        }
        try registry.register(#"VoiceOver reads the row countdown as "([^"]+)""#) { world, captures in
            #expect(CompactTimerStyle.accessibilityValue(for: world.engine, at: world.clock.now()) == captures[0])
        }
        try registry.register(#"the priority order remains "([^"]+)" then "([^"]+)""#) { world, captures in
            #expect(world.engine.planningListOrder(for: world.engine.rankedPlan()).map(\.title) == captures)
        }
        let liveStep = #"the "([^"]+)" row shows a solid dot, a solid-stroke hollow in-progress dot, and a dashed dot"#
        try registry.register(liveStep) { world, captures in
            let task = try world.task(titled: captures[0])
            let pips = world.engine.effortPips(for: task)
            #expect(world.engine.presentedTimerTarget == .task(task.id))
            #expect(pips.map(\.kind) == [.completed, .active, .remaining])
            let active = try #require(pips.first { $0.kind == .active })
            let rendered = ImageRenderer(content: TaskEffortDots(pips: [active]))
            let expected = ImageRenderer(content: Circle()
                .strokeBorder(YishiPalette.focus, lineWidth: 1.2)
                .frame(width: 12, height: 12))
            let pixels = try #require(rendered.cgImage?.dataProvider?.data)
            let ringPixels = try #require(expected.cgImage?.dataProvider?.data)
            #expect(pixels == ringPixels)
        }
        try registry.register(#"I complete "([^"]+)" from its row"#) { world, captures in
            let task = try world.task(titled: captures[0])
            world.engine.completeTask(task.id)
        }
        try registry.register(#"the priority order contains only "([^"]+)""#) { world, captures in
            #expect(world.engine.planningListOrder(for: world.engine.rankedPlan()).map(\.title) == captures)
            #expect(world.engine.presentedTimerTarget == nil)
        }
    }

    private static func registerReminderSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("an open task with an all-day reminder for tomorrow") { world, _ in
            let date = world.clock.now().addingTimeInterval(24 * 3600)
            let task = try #require(world.engine.addTask(
                title: "Reminder", deadline: TaskItem.encodedAllDayDeadline(for: date),
                isDueAllDay: true, reminder: .dayAtNine
            ))
            world.originalReminder = TaskReminderRequest.desired(for: [task], after: world.clock.now()).first
            _ = try #require(world.originalReminder)
        }
        try registry.register("I complete the task with the reminder") { world, _ in
            let id = try #require(world.originalReminder?.taskID)
            world.engine.completeTask(id)
        }
        try registry.register("the device cancels its pending reminder") { world, _ in
            let request = try #require(world.originalReminder)
            let desired = TaskReminderRequest.desired(for: world.engine.tasks, after: world.clock.now())
            #expect(TaskReminderChanges(desired: desired, pending: [request]).cancel == [request.id])
        }
        try registry.register("I restore the task with the reminder") { world, _ in
            let id = try #require(world.originalReminder?.taskID)
            world.engine.restoreTask(id)
        }
        try registry.register("the device schedules the original reminder again") { world, _ in
            let request = try #require(world.originalReminder)
            let desired = TaskReminderRequest.desired(for: world.engine.tasks, after: world.clock.now())
            #expect(TaskReminderChanges(desired: desired, pending: []).schedule == [request])
        }
        try registry.register("the phone sets an all-day due date and day-before reminder") { world, _ in
            let old = world.sync.phone
            let index = try #require(old.tasks.indices.first)
            world.sync.phone.tasks[index].deadline = TaskItem.encodedAllDayDeadline(for: world.clock.now())
            world.sync.phone.tasks[index].isDueAllDay = true
            world.sync.phone.tasks[index].reminder = .dayBeforeAtNine
            world.sync.phoneReplica.capture(old: old, new: world.sync.phone, now: world.clock.now().addingTimeInterval(1))
        }
        try registry.register(#"the Mac has the all-day due date and day-before reminder on "([^"]+)""#) { world, captures in
            let task = try #require(world.sync.mac.tasks.first { $0.title == captures[0] })
            #expect(task.isDueAllDay)
            #expect(task.deadline == world.sync.phone.tasks.first?.deadline)
            #expect(task.reminder == .dayBeforeAtNine)
        }
    }
}
