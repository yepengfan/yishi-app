import Foundation
import Testing
import YishiCore

@MainActor
enum LocalizationBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("(\\d+) minutes? of focus in \"([^\"]+)\" reads \"([^\"]+)\"") { _, captures in
            let minutes = try #require(Int(captures[0]))
            let locale = Locale(identifier: captures[1])
            #expect(FocusText.minutes(minutes, locale: locale) == captures[2])
        }

        try registry.register("the queue index should list \"([^\"]+)\" in order") { world, captures in
            let expected = captures[0].components(separatedBy: ", ")
            let sections = BudgetedQueueEngine.sections(from: world.engine.queueEvaluations())
            #expect(sections.flatMap(\.evaluations).map(\.queue.name) == expected)
        }
    }
}
