import Foundation
import Testing
import YishiCore

@MainActor
enum SettingsPageBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("focus takes (\\d+) of (\\d+) minutes in the round picture") { world, captures in
            let minutes = try captures.map { try #require(Double($0)) }
            let round = FocusRoundPicture(settings: world.engine.settings)
            #expect(abs(round.focusShare - minutes[0] / minutes[1]) < 0.000_1)
        }
        try registry.register("the round picture ends with (a break|open-ended overtime)") { world, captures in
            let round = FocusRoundPicture(settings: world.engine.settings)
            #expect(round.isOpenEnded == (captures[0] == "open-ended overtime"))
        }
        let sleep = "sleep fills the day picture from (\\d+) to (\\d+) hours after noon"
        try registry.register(sleep) { world, captures in
            let hours = try captures.map { try #require(Int($0)) }
            #expect(world.replay.sleep.minutesAfterNoon == [hours[0] * 60..<hours[1] * 60])
        }
        try registry.register("the day picture has no sleep") { world, _ in
            #expect(world.replay.sleep.minutesAfterNoon.isEmpty)
        }
    }
}
