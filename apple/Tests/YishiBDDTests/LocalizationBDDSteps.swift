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

        try registry.register(#"the New Queue field "([^"]+)" has prompt "([^"]+)" in English"#) { _, captures in
            let catalog = try uiCatalog()
            #expect(catalog.translation(of: captures[0], in: "en") == captures[0])
            #expect(catalog.translation(of: captures[1], in: "en") == captures[1])
        }
        try registry.register(#"no text calls the page "([^"]+)" or "([^"]+)""#) { _, captures in
            let values = try uiCatalog().values
            for name in captures { #expect(values.filter { $0.contains(name) } == []) }
        }
        try registry.register(#"the text "([^"]+)" reads "([^"]+)" in Simplified Chinese"#) { _, captures in
            let catalog = try uiCatalog()
            #expect(catalog.translation(of: captures[0], in: "zh-Hans") == captures[1])
        }
        let chineseField = #""([^"]+)" and "([^"]+)" read "([^"]+)" and "([^"]+)" in Simplified Chinese"#
        try registry.register(chineseField) { _, captures in
            let catalog = try uiCatalog()
            #expect(catalog.translation(of: captures[0], in: "zh-Hans") == captures[2])
            #expect(catalog.translation(of: captures[1], in: "zh-Hans") == captures[3])
        }
    }

    private static func uiCatalog() throws -> Catalog {
        let apple = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: apple.appending(path: "Sources/YishiUI/Localizable.xcstrings"))
        return try JSONDecoder().decode(Catalog.self, from: data)
    }
}

private struct Catalog: Decodable {
    struct Entry: Decodable {
        let localizations: [String: Localization]?
    }

    struct Localization: Decodable {
        let stringUnit: StringUnit?
    }

    struct StringUnit: Decodable {
        let value: String
    }

    let strings: [String: Entry]

    var values: [String] {
        strings.values.flatMap { ($0.localizations ?? [:]).values.compactMap(\.stringUnit?.value) }
    }

    func translation(of key: String, in language: String) -> String? {
        strings[key]?.localizations?[language]?.stringUnit?.value
    }
}
