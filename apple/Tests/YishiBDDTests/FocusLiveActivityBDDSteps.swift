import Testing
@testable import YishiCore

@MainActor
enum FocusLiveActivityBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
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
}
