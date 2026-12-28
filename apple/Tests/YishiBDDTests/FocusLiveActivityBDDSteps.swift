import Foundation
import Testing
@testable import YishiCore

@MainActor
enum FocusLiveActivityBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registerTimerRecoverySteps(on: registry)
        let pattern = #"the Live Activity should show a (terracotta|slate) (countdown|elapsed timer|finished break)"#
            + #" for "([^"]+)""#
        try registry.register(pattern) { world, values in
            let snapshot = try #require(world.engine.liveActivitySnapshot())
            let task = try world.task(titled: values[2])
            let url = try #require(snapshot.deepLinkURL)
            #expect(snapshot.taskTitle == task.title)
            #expect(TimerTarget(deepLinkURL: url) == .task(task.id))
            #expect(snapshot.tint == (values[0] == "terracotta" ? .terracotta : .slate))
            switch values[1] {
            case "countdown":
                let interval = snapshot.startedAt...snapshot.plannedEndAt
                #expect(snapshot.timer == .countdown(interval))
                #expect(snapshot.ring == .countdown(interval))
            case "elapsed timer":
                #expect(snapshot.timer == .elapsed(since: snapshot.plannedEndAt))
                #expect(snapshot.ring == .fixed(1))
            default:
                #expect(snapshot.timer == .fixed("0:00"))
                #expect(snapshot.ring == .fixed(1))
            }
        }
    }

    private static func registerTimerRecoverySteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("(\\d+) minutes pass without timer reconciliation") { world, captures in
            let minutes = try #require(Int(captures[0]))
            world.clock.advance(by: TimeInterval(minutes * 60))
        }
        try registry.register("I reconcile the timer on return to the foreground") { world, _ in
            world.engine.tick()
        }
        try registry.register("the timer should show Break over") { world, _ in
            #expect(world.engine.effectivePhase(at: world.clock.now()) == .breakOver)
        }
        try registry.register("the timer surfaces should show no timer") { world, _ in
            let engine = world.engine
            let now = world.clock.now()
            #expect(engine.effectivePhase(at: now) == .ready)
            #expect(engine.menuBarCompactTimeText(at: now) == nil)
            #expect(engine.liveActivitySnapshot(at: now) == nil)
            #expect(engine.taskWidgetSnapshot().canStart(at: now))
        }
        try registry.register("the timer should be gone") { world, _ in
            #expect(world.engine.phase == .ready)
            #expect(world.engine.presentedTimerTarget == nil)
            #expect(world.engine.timerDraft == nil)
            #expect(world.engine.liveActivitySnapshot() == nil)
        }
        let effortStep = #"task "([^"]+)" should show ([0-9]+) completed blocks in Tasks and the Live Activity"#
        try registry.register(effortStep) { world, captures in
            let task = try world.task(titled: captures[0])
            let count = try #require(Int(captures[1]))
            let pips = world.engine.effortPips(for: task)
            #expect(pips.filter { $0.kind == .completed }.count == count)
            #expect(world.engine.liveActivitySnapshot()?.completedPomodoros == count)
        }
    }
}
