import Foundation
import Testing
import YishiCore
@testable import YishiUI

@MainActor
enum PlanningRadarBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(#"Tasks shows "([^"]+)" and no radar"#) { world, captures in
            #expect(PlanningEmptyTasks(engine: world.engine, plan: world.engine.rankedPlan()) {}?.title == captures[0])
        }
        try registry.register("Tasks shows the radar") { world, _ in
            #expect(PlanningEmptyTasks(engine: world.engine, plan: world.engine.rankedPlan()) {} == nil)
        }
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
                #expect(group.radarX == task.radarX)
            }
        }
        try registerOpening(on: registry)
    }

    private static func registerOpening(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let card = PlanningRadarOpening.Card(width: 361, lineHeight: 48, lineTrack: 50...290)
        try registry.register(
            "each radar dot starts at its place on the line and ends at its place on the open radar"
        ) { world, _ in
            let line = PlanningRadarOpening(progress: 0)
            let track = line.plot(in: card)
            let open = PlanningRadarOpening(progress: 1).plot(in: card)
            for group in PlanningRadarLineGroup.groups(plan(in: world), width: track.width, spacing: 18) {
                for task in group.evaluations {
                    let start = line.dot(task, importance: task.task.importanceScore, in: group, size: track.size)
                    #expect(start == line.number(group, size: track.size) && start.y == track.height / 2)
                    let end = PlanningRadarOpening(progress: 1)
                        .dot(task, importance: task.task.importanceScore, in: group, size: open.size)
                    let padding = open.width * PlanningEngine.radarHorizontalPaddingRatio
                    let place = PlanningEngine.projectedX(for: task.radarX, width: open.width, paddingX: padding)
                    #expect(abs(end.x - place) < 0.001)
                }
            }
        }
        try registry.register(
            "the number on the line lies between the dots it opens into while the radar opens"
        ) { world, _ in
            let numbers = PlanningRadarLineGroup.groups(plan(in: world), width: 240, spacing: 18)
                .filter { $0.evaluations.count > 1 }
            #expect(numbers.count == 1)
            for percent in 0...100 {
                let opening = PlanningRadarOpening(progress: Double(percent) / 100)
                let size = opening.plot(in: card).size
                for group in numbers {
                    let dots = group.evaluations.map {
                        opening.dot($0, importance: $0.task.importanceScore, in: group, size: size).x
                    }
                    let x = opening.number(group, size: size).x
                    #expect(x >= (dots.min() ?? 0) - 0.001 && x <= (dots.max() ?? 0) + 0.001)
                }
            }
        }
        try registry.register("the radar tiles stay below the words while they are as wide as the card") { _, _ in
            for percent in 0...100 {
                let plot = PlanningRadarOpening(progress: Double(percent) / 100).plot(in: card)
                #expect(plot.minX >= card.lineTrack.lowerBound - 10 || plot.minY >= 33)
            }
        }
        let release = "a radar let go at ([0-9]+) percent( while it moves (?:down|up) quickly)? (opens|closes)"
        try registry.register(release) { _, captures in
            let velocity = captures[1].contains("down") ? 3.0 : captures[1].contains("up") ? -3 : 0
            let progress = try #require(Double(captures[0])) / 100
            #expect(PlanningRadarOpening(progress: progress).opens(velocity: velocity) == (captures[2] == "opens"))
        }
        try registry.register("a radar pulled past its ends moves less than the finger") { _, _ in
            #expect((1.01..<1.2).contains(PlanningRadarOpening.following(1.5)))
            #expect((-0.2 ..< -0.01).contains(PlanningRadarOpening.following(-0.5)))
            #expect(PlanningRadarOpening.following(0.4) == 0.4)
        }
    }

    private static func plan(in world: YishiBDDWorld) -> [PlannedTaskEvaluation] {
        world.engine.rankedPlan(at: world.clock.now())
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
