import Testing
import YishiCore
@testable import YishiUI

@MainActor
enum TouchFeedbackBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"I press start for "([^"]+)" in the app"#) { world, captures in
            let target = TimerTarget.task(try world.task(titled: captures[0]).id)
            world.touchFeedback.press(world.engine) { _ = world.engine.startTimer(for: target, replacingActive: true) }
        }
        try registry.register("I press (stop|pause) in the app") { world, captures in
            world.touchFeedback.press(world.engine) {
                if captures[0] == "stop" { world.engine.stopFocusSession() } else { world.engine.pauseFocus() }
            }
        }
        try registry.register(#"I press the circle of "([^"]+)" in the app"#) { world, captures in
            let id = try world.task(titled: captures[0]).id
            world.touchFeedback.press(world.engine) { _ = world.engine.completeTask(id) }
        }
        try registry.register(#"another surface completes "([^"]+)""#) { world, captures in
            _ = world.engine.completeTask(try world.task(titled: captures[0]).id)
        }
        try registry.register("the iPhone has given ([0-9]+) taps?") { world, captures in
            #expect(world.touchFeedback.count == Int(captures[0]))
        }
    }
}
