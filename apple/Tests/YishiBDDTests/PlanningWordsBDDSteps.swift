import Foundation
import Testing
import YishiCore
@testable import YishiUI

@MainActor
enum PlanningWordsBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let languages = #" says "([^"]+)" in English and "([^"]+)" in Chinese"#
        try registry.register("the first row" + languages) { world, captures in
            let first = try #require(world.engine.rankedPlan(at: world.clock.now()).first)
            for (language, text) in zip(["en", "zh-Hans"], captures) {
                #expect(PlanningFormatting.nextKicker(for: first, locale: Locale(identifier: language)) == text)
            }
        }
        try registry.register("the radar line" + languages) { world, captures in
            let plan = world.engine.rankedPlan(at: world.clock.now())
            for (language, text) in zip(["en", "zh-Hans"], captures) {
                #expect(PlanningFormatting.radarSummary(plan, locale: Locale(identifier: language)) == text)
            }
        }
    }
}
