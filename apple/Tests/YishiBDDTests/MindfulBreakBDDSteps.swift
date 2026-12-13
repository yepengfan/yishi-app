import Foundation
import Testing
@testable import YishiCore

@MainActor
enum MindfulBreakBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a timer on an iPhone opted in to Apple Health") { world, _ in
            let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
            let recorder = MindfulBreakRecorder(writer: BDDMindfulWriter(), defaults: defaults)
            recorder.refreshAuthorization()
            recorder.enableIfAuthorized()
            world.mindfulBreakRecorder = recorder
            world.engine.attachMindfulBreakRecorder(recorder)
        }
        try registry.register("a timer on a Mac") { world, _ in
            #expect(world.engine.mindfulBreakRecorder == nil)
        }
        try registry.register("a one-minute focus and five-minute break are started") { world, _ in
            world.engine.settings = FocusSettings(focusMinutes: 1, breakMinutes: 5)
            let task = try #require(world.engine.addTask(title: "Plan"))
            world.engine.openTimer(for: .task(task.id))
            world.engine.startFocus()
        }
        try registry.register(#"I skip the break after ([0-9]+) seconds"#) { world, values in
            world.clock.advance(by: 60 + (try #require(Double(values[0]))))
            world.engine.skipBreak()
        }
        try registry.register("the timer next runs after the break deadline") { world, _ in
            world.clock.advance(by: 500)
            world.engine.tick()
        }
        try registry.register(#"one mindful session of ([0-9]+) seconds is pending"#) { world, values in
            let duration = try #require(Double(values[0]))
            let pending = try #require(world.mindfulBreakRecorder).pendingSamples
            #expect(pending.map(\.duration) == [duration])
            #expect(pending.first?.startedAt == YishiBDDWorld.referenceDate.addingTimeInterval(60))
        }
        try registry.register("no mindful session is pending") { world, _ in
            #expect(world.mindfulBreakRecorder?.pendingSamples.isEmpty ?? true)
        }
        try registry.register(#"the app confirms the recording ([0-9]+) seconds after the break ends"#) { world, values in
            world.clock.advance(by: 360 + (try #require(Double(values[0]))))
            world.engine.tick()
        }
        try registry.register("the confirmation (can show a banner|is list only)") { world, values in
            let sample = try #require(world.mindfulBreakRecorder?.pendingSamples.first)
            #expect(world.engine.shouldPresentMindfulBreakBanner(for: sample) == (values[0] == "can show a banner"))
        }
    }
}

private struct BDDMindfulWriter: MindfulBreakWriting {
    var authorization: MindfulBreakAuthorization { .authorized }

    func requestAuthorization() async throws {}
    func write(_ sample: MindfulBreakSample) async throws {}
}
