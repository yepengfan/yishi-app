import XCTest

#if DEBUG
@MainActor
final class YishiResumeFirstUITests: XCTestCase {
    private let primaryID = "11111111-1111-1111-1111-111111111111"
    private let resumedID = "22222222-2222-2222-2222-222222222222"
    private let otherID = "33333333-3333-3333-3333-333333333333"

    func testEnglishLight() { exercise(language: "en", dark: false) }
    func testEnglishDark() { exercise(language: "en", dark: true) }
    func testChineseLight() { exercise(language: "zh-Hans", dark: false) }
    func testChineseDark() { exercise(language: "zh-Hans", dark: true) }

    private func exercise(language: String, dark: Bool) {
        continueAfterFailure = false
        let evidence = "resume-first-\(language)-\(dark ? "dark" : "light")"
        let app = launch(language: language, dark: dark, arguments: [])
        assertHero(primaryID, in: app)
        capture("\(evidence)-automatic", in: app)

        _ = launch(language: language, dark: dark, arguments: ["--demo-resume-running"])
        assertHero(primaryID, in: app)
        capture("\(evidence)-running", in: app)
        #if os(macOS)
        activate(app.buttons["task-timer-\(resumedID)"].firstMatch)
        #else
        activate(app.buttons["mini-timer-open"].firstMatch)
        #endif
        activate(app.buttons["focus-control-stop.fill"].firstMatch)
        let collapse = app.buttons["collapse-timer"].firstMatch
        if collapse.exists && collapse.isHittable { activate(collapse) }
        assertHero(resumedID, in: app)
        assertHeading(language == "en" ? "Today · 2" : "今天 · 2 项", in: app)
        XCTAssertEqual(app.buttons.matching(identifier: "task-details-\(resumedID)").count, 1)
        capture("\(evidence)-stopped", in: app)

        activate(app.buttons["task-test-advance-day"].firstMatch)
        assertHero(primaryID, in: app)
        assertHeading(language == "en" ? "Today · 1" : "今天 · 1 项", in: app)
        capture("\(evidence)-next-day", in: app)

        _ = launch(language: language, dark: dark, arguments: ["--demo-resume-stopped", "--demo-resume-urgent"])
        assertHero(otherID, in: app)
        XCTAssertLessThan(row(otherID, in: app).frame.midY, row(resumedID, in: app).frame.midY)
        XCTAssertLessThan(row(resumedID, in: app).frame.midY, row(primaryID, in: app).frame.midY)
        capture("\(evidence)-urgent", in: app)

        activate(app.buttons["task-complete-\(resumedID)"].firstMatch)
        XCTAssertTrue(row(resumedID, in: app).waitForNonExistence(timeout: 5))
        assertHero(otherID, in: app)
        capture("\(evidence)-completed", in: app)

        _ = launch(language: language, dark: dark, arguments: ["--demo-resume-stopped", "--demo-resume-no-today"])
        assertHero(resumedID, in: app)
        assertHeading(language == "en" ? "Priority order · 2" : "防滑落顺位 · 2 项", in: app)
        capture("\(evidence)-undated-without-today", in: app)

        _ = launch(language: language, dark: dark, arguments: ["--demo-resume-stopped", "--demo-resume-manual"])
        assertHero(otherID, in: app)
        capture("\(evidence)-manual", in: app)
        activate(app.buttons["task-restore-automatic-order"].firstMatch)
        assertHero(resumedID, in: app)
        capture("\(evidence)-restored", in: app)
    }

    private func launch(language: String, dark: Bool, arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        if app.state != .notRunning && app.state != .unknown { app.terminate() }
        app.launchArguments = [
            "--seed-demo", "--demo-resume-first", "--demo-later-clock-control", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ] + arguments
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
    }

    private func row(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["task-details-\(id)"].firstMatch
    }

    private func assertHero(_ id: String, in app: XCUIApplication) {
        let task = row(id, in: app)
        let isHero = NSPredicate { _, _ in task.exists && task.label.lowercased().contains("next #1") }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: isHero, object: nil)], timeout: 5), .completed)
    }

    private func assertHeading(_ expected: String, in app: XCUIApplication) {
        let headers = app.descendants(matching: .any).matching(identifier: "task-priority-header")
        let heading = headers.firstMatch
        #if os(macOS)
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        XCTAssertEqual(headers.count, 1, heading.debugDescription)
        // XCTest exposes the title in the window query but misses it when scoped to the header group.
        let title = app.mainTestWindow.staticTexts[expected].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), heading.debugDescription)
        XCTAssertEqual(title.label, expected)
        let titleFrame = title.frame
        XCTAssertTrue(heading.frame.contains(CGPoint(x: titleFrame.midX, y: titleFrame.midY)), heading.debugDescription)
        #else
        let label = heading.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", expected, expected))
        XCTAssertTrue(label.firstMatch.waitForExistence(timeout: 5), heading.debugDescription)
        #endif
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5) && element.isHittable, element.debugDescription)
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        #if os(macOS)
        let image = app.mainTestWindow.screenshot()
        #else
        let image = app.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
