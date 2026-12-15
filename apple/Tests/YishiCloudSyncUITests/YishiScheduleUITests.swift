import XCTest

@MainActor
final class YishiScheduleUITests: XCTestCase {
    func testEnglishLight() { exerciseSchedule(language: "en", dark: false) }
    func testEnglishDark() { exerciseSchedule(language: "en", dark: true) }
    func testChineseLight() { exerciseSchedule(language: "zh-Hans", dark: false) }
    func testChineseDark() { exerciseSchedule(language: "zh-Hans", dark: true) }

    private func exerciseSchedule(language: String, dark: Bool) {
        continueAfterFailure = false
        let app = launchScheduleFixture(language: language, dark: dark)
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
        let revealed = app.buttons["task-details-11111111-1111-1111-1111-111111111111"].firstMatch
        waitForSelection(of: revealed)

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

    #if os(iOS)
    func testTimelineMinimizesTabBarWithTimerAccessory() {
        continueAfterFailure = false
        let app = launchScheduleFixture(language: "en", dark: false)
        openSchedule(in: app, language: "en")
        let timer = app.buttons["mini-timer-open"].firstMatch
        let tab = app.tabBars.buttons["Schedule"].firstMatch
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(tab.frame.midY - timer.frame.midY, 28)

        let scroll = app.scrollViews["schedule-scroll"].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 4))
        let lower = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68))
        let upper = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        lower.press(forDuration: 0.1, thenDragTo: upper, withVelocity: .slow, thenHoldForDuration: 0)
        let collapsed = NSPredicate { _, _ in
            tab.isHittable && timer.isHittable && abs(tab.frame.midY - timer.frame.midY) < 20
        }
        let expectation = XCTNSPredicateExpectation(predicate: collapsed, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
        capture("06 Timer accessory with minimized tab bar", app)
    }
    #endif

    private func launchScheduleFixture(language: String, dark: Bool) -> XCUIApplication {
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
        return app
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
        waitForSelection(of: running)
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
        let schedule = element("sidebar-schedule", in: app)
        let tasks = element("sidebar-tasks", in: app)
        XCTAssertLessThan(schedule.frame.minY, tasks.frame.minY)
        activate(schedule)
        #else
        let title = language == "en" ? "Schedule" : "日程"
        let tab = app.tabBars.buttons[title]
        XCTAssertTrue(tab.waitForExistence(timeout: 4))
        XCTAssertEqual(app.tabBars.buttons.element(boundBy: 0).label, title)
        activate(tab)
        #endif
    }

    private func waitForSelection(of element: XCUIElement) {
        let selected = NSPredicate { _, _ in element.exists && element.isSelected }
        let expectation = XCTNSPredicateExpectation(predicate: selected, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 4), .completed)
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
