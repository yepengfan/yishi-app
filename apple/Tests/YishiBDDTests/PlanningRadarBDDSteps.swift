import Foundation
import Testing
import YishiCore
@testable import YishiUI

@MainActor
enum PlanningRadarBDDSteps {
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
        try registry.register("the one-line radar" + languages) { world, captures in
            let plan = world.engine.rankedPlan(at: world.clock.now())
            for (language, text) in zip(["en", "zh-Hans"], captures) {
                #expect(PlanningFormatting.radarLineSummary(plan, locale: Locale(identifier: language)) == text)
            }
        }
        try registry.register("the one-line radar shows 2 separate dots") { world, _ in
            #expect(groups(in: world).map(\.evaluations.count) == [1, 1])
        }
        let dots = "the one-line radar shows a dot for ([0-9]+) tasks? and a dot for ([0-9]+) tasks"
        try registry.register(dots) { world, captures in
            #expect(groups(in: world).map(\.evaluations.count) == captures.compactMap { Int($0) })
        }
        try registry.register("each dot on the one-line radar lies at the position of its task on the time axis") { world, _ in
            for group in groups(in: world) {
                let task = try #require(group.evaluations.first)
                #expect(group.x == PlanningEngine.projectedX(for: task.radarX, width: 200, paddingX: 17))
            }
        }
    }

    private static func groups(in world: YishiBDDWorld) -> [PlanningRadarLineGroup] {
        PlanningRadarLineGroup.groups(world.engine.rankedPlan(at: world.clock.now()), width: 200, spacing: 18)
    }
}
