import XCTest

@MainActor
final class YishiScheduleUITests: XCTestCase {
    func testEnglishLight() { exerciseSchedule(language: "en", dark: false) }
    func testEnglishDark() { exerciseSchedule(language: "en", dark: true) }
    func testChineseLight() { exerciseSchedule(language: "zh-Hans", dark: false) }
    func testChineseDark() { exerciseSchedule(language: "zh-Hans", dark: true) }

    private func exerciseSchedule(language: String, dark: Bool) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-schedule", "--demo-no-live-activity", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN"
        ]
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        XCTAssertTrue(element("task-new", in: app).waitForExistence(timeout: 8))
        openSchedule(in: app, language: language)

        let running = app.buttons["schedule-focus-running"].firstMatch
        XCTAssertTrue(running.waitForExistence(timeout: 5))
        capture("01 Today running", app)
        activate(running)
        XCTAssertTrue(element("schedule-focus-detail", in: app).waitForExistence(timeout: 4))
        capture("02 Session detail", app)
        activate(app.buttons["schedule-open-task"].firstMatch)
        XCTAssertTrue(element("task-new", in: app).waitForExistence(timeout: 5))

        openSchedule(in: app, language: language)
        exerciseBreakdown(in: app)
        exerciseCalendar(in: app)
        activate(app.buttons["schedule-previous"].firstMatch)
        XCTAssertTrue(app.buttons["schedule-today"].firstMatch.waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["schedule-focus-overrun"].firstMatch.waitForExistence(timeout: 4))
        capture("04 Past day", app)
        activate(app.buttons["schedule-today"].firstMatch)
        XCTAssertTrue(running.waitForExistence(timeout: 4))
        activate(app.buttons["schedule-next"].firstMatch)
        XCTAssertTrue(app.buttons["schedule-event-tomorrow"].firstMatch.waitForExistence(timeout: 4))
        XCTAssertFalse(running.exists)
        capture("05 Future day", app)
    }

    private func exerciseBreakdown(in app: XCUIApplication) {
        #if os(iOS)
        activate(app.buttons["schedule-timed"].firstMatch)
        #endif
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "schedule-task-")).firstMatch
        activate(row)
        capture("03 Breakdown", app)
        #if os(iOS)
        activate(app.buttons["schedule-breakdown-done"].firstMatch)
        #endif
        let running = app.buttons["schedule-focus-running"].firstMatch
        let selected = NSPredicate(format: "selected == true")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: running)], timeout: 4),
                       .completed)
        #if os(iOS)
        activate(app.buttons["schedule-timed"].firstMatch)
        #endif
        activate(row)
        #if os(iOS)
        activate(app.buttons["schedule-breakdown-done"].firstMatch)
        #endif
        XCTAssertFalse(running.isSelected)
    }

    private func exerciseCalendar(in app: XCUIApplication) {
        activate(app.buttons["schedule-event-free"].firstMatch)
        XCTAssertTrue(element("schedule-event-detail", in: app).waitForExistence(timeout: 4))
        XCTAssertTrue(element("schedule-event-free-marker", in: app).exists)
        activate(app.buttons["schedule-detail-done"].firstMatch)
    }

    private func openSchedule(in app: XCUIApplication, language: String) {
        #if os(macOS)
        activate(element("sidebar-schedule", in: app))
        #else
        let title = language == "en" ? "Schedule" : "日程"
        let tab = app.tabBars.buttons[title]
        XCTAssertTrue(tab.waitForExistence(timeout: 4))
        XCTAssertEqual(app.tabBars.buttons.element(boundBy: 0).label, title)
        activate(tab)
        #endif
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.debugDescription)
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        #if os(macOS)
        let screenshot = app.mainTestWindow.screenshot()
        #else
        let screenshot = app.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
