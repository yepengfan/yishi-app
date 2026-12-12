import XCTest

extension YishiTaskFirstUITests {
    func testSecondaryPlayEnglishLight() throws { try checkSecondaryPlay(language: "en", dark: false) }
    func testSecondaryPlayEnglishDark() throws { try checkSecondaryPlay(language: "en", dark: true) }
    func testSecondaryPlayChineseLight() throws { try checkSecondaryPlay(language: "zh-Hans", dark: false) }
    func testSecondaryPlayChineseDark() throws { try checkSecondaryPlay(language: "zh-Hans", dark: true) }

    private func checkSecondaryPlay(language: String, dark: Bool) throws {
        let app = launch(language: language, dark: dark, arguments: ["--demo-scroll-candidates"])
        let suggestionPrefix = language == "en" ? "Start focusing on " : "开始专注队列 "
        let suggestions = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", suggestionPrefix))
        show(suggestions.firstMatch, in: app)
        capture("Tasks \(language) \(dark ? "dark" : "light") secondary play", app)

        let taskButtons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "task-timer-"))
        let standardButton = taskButtons.allElementsBoundByIndex.last { $0.identifier != "task-timer-\(report)" && $0.isHittable }
        let taskFrame = try XCTUnwrap(standardButton).frame
        XCTAssertEqual(suggestions.count, 2)
        for suggestion in suggestions.allElementsBoundByIndex {
            let suggestionFrame = suggestion.frame
            XCTAssertEqual(suggestionFrame.width, taskFrame.width, accuracy: 0.5)
            XCTAssertEqual(suggestionFrame.height, taskFrame.height, accuracy: 0.5)
            XCTAssertEqual(suggestionFrame.maxX, taskFrame.maxX, accuracy: 0.5)
        }
    }
}
