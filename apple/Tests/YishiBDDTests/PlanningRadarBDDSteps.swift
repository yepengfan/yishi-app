import Foundation
import Testing
import YishiCore
@testable import YishiUI

@MainActor
enum PlanningRadarBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let languages = #" says "([^"]+)" in English and "([^"]+)" in Chinese"#
        try registry.register(#"the open radar counts "([^"]+)" in English and "([^"]+)" in Chinese"#) { world, captures in
            let plan = world.engine.rankedPlan(at: world.clock.now())
            for ((language, comma), text) in zip([("en", ", "), ("zh-Hans", "\u{FF0C}")], captures) {
                let counts = [true, false].map {
                    PlanningFormatting.urgencyCount(plan, isUrgent: $0, locale: Locale(identifier: language))
                }
                #expect(counts.joined(separator: comma) == text)
            }
        }
        let dot = #"VoiceOver reads the radar dot of "([^"]+)" as "([^"]+)" in English and "([^"]+)" in Chinese"#
        try registry.register(dot) { world, captures in
            let quadrant = try world.evaluation(titled: captures[0]).quadrant
            for (language, text) in zip(["en", "zh-Hans"], captures.dropFirst()) {
                #expect(PlanningFormatting.priorityLabel(for: quadrant, locale: Locale(identifier: language)) == text)
            }
        }
        try registry.register(#"the row of "([^"]+)" shows its (time|dots)"#) { world, captures in
            let pips = world.engine.effortPips(for: try world.task(titled: captures[0]))
            #expect(pips.hasStarted == (captures[1] == "dots"))
        }
        try registry.register("the task list has one card with 1 row") { world, _ in
            #expect(cards(in: world) == [1])
        }
        try registry.register("the task list has a card with ([0-9]+) rows? and a card with ([0-9]+) rows") { world, captures in
            #expect(cards(in: world) == captures.compactMap { Int($0) })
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

    /// The number of rows in each card, read from the place each row gets.
    private static func cards(in world: YishiBDDWorld) -> [Int] {
        let plan = world.engine.rankedPlan(at: world.clock.now())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let groups = PlanningVisibleTaskGroups(
            world.engine.planningTaskGroups(for: plan, at: world.clock.now(), calendar: calendar), evaluations: plan
        )
        var cards: [Int] = []
        for evaluation in groups.main {
            let place = groups.place(of: evaluation.id)
            if place.isFirst { cards.append(0) }
            cards[cards.count - 1] += 1
        }
        #expect(groups.main.last.map { groups.place(of: $0.id).isLast } == true)
        return cards
    }

    private static func groups(in world: YishiBDDWorld) -> [PlanningRadarLineGroup] {
        PlanningRadarLineGroup.groups(world.engine.rankedPlan(at: world.clock.now()), width: 200, spacing: 18)
    }
}
