import XCTest

@MainActor
final class YishiTimerAlertDeliveryUITests: XCTestCase {
    func testEnglishLightNotificationStates() throws { try captureNotificationStates(language: "en", dark: false) }
    func testChineseDarkNotificationStates() throws { try captureNotificationStates(language: "zh-Hans", dark: true) }

    private func captureNotificationStates(language: String, dark: Bool) throws {
        continueAfterFailure = false
        let app = try launchForTimerDelivery(language: language, dark: dark, arguments: ["--demo-timer-delivery-screenshots"])
        let taskTimer = app.buttons["task-timer-11111111-1111-1111-1111-111111111111"]
        #if os(iOS)
        let reopen = app.buttons["mini-timer-open"]
        #else
        let reopen = taskTimer
        #endif
        let collapse = app.buttons["collapse-timer"]
        let play = app.buttons["focus-control-play.fill"]
        let variant = "\(language)-\(dark ? "dark" : "light")"
        let focusTitle = language == "en" ? "Focus time's up" : "专注时间到"
        let breakTitle = "Break over"
        activate(taskTimer)
        activate(play)
        activate(collapse)
        assertTimerDelivery(focusTitle, in: app, timeout: 22)
        capture("\(variant) 01 Focus alert", in: app)
        // One real alert shows the Chinese text. BreakOverNotificationTests has the titles in both languages.
        guard language == "en" else { return }
        completeAnotherTask(keeping: focusTitle, in: app)
        assertTimerDelivery(breakTitle, in: app, timeout: 22)
        capture("\(variant) 02 Break alert", in: app)
        activate(reopen)
        activate(play)
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].waitForExistence(timeout: 4))
        activate(collapse)
        assertTimerDelivery("None", in: app)
        capture("\(variant) 03 Alerts cleared", in: app)
        activate(reopen)
        activate(app.buttons["focus-control-stop.fill"])
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        #if os(macOS)
        let screenshot = app.mainTestWindow.screenshot()
        #else
        let screenshot = XCUIScreen.main.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    #if os(macOS)
    func testDeliveredTimerAlertsKeepTheLatestAndClearAfterActing() throws {
        continueAfterFailure = false
        let app = try launchForTimerDelivery()
        let taskTimer = app.buttons["task-timer-11111111-1111-1111-1111-111111111111"]
        activate(taskTimer)
        let play = app.buttons["focus-control-play.fill"]
        activate(play)
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].waitForExistence(timeout: 4))
        app.typeKey("h", modifierFlags: .command)
        let inBackground = NSPredicate { _, _ in app.state != .runningForeground }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: inBackground, object: nil)], timeout: 5),
                       .completed)
        let waitForBreakEnd = expectation(description: "Both timer deadlines pass with Next hidden")
        DispatchQueue.main.asyncAfter(deadline: .now() + 36) { waitForBreakEnd.fulfill() }
        wait(for: [waitForBreakEnd], timeout: 42)
        XCTAssertNotEqual(app.state, .runningForeground)
        app.activate()
        assertTimerDelivery("Break over", in: app, identifier: "timer-background-alerts")
        assertTimerDelivery("None", in: app)
    }
    #endif

    /// Work on another task is no answer to the timer, so its alert stays.
    private func completeAnotherTask(keeping alert: String, in app: XCUIApplication) {
        let otherTask = app.buttons["task-complete-22222222-2222-2222-2222-222222222222"]
        activate(otherTask)
        XCTAssertTrue(otherTask.waitForNonExistence(timeout: 5))
        let list = app.staticTexts["timer-delivered-alerts"]
        let removed = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in self.timerDeliveryText(list) != alert }, object: nil
        )
        removed.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 2), .completed, timerDeliveryText(list))
    }

    #if os(iOS)
    func testTheInstalledAppMaySendTimeSensitiveAlerts() throws {
        continueAfterFailure = false
        let app = try launchForTimerDelivery()
        let setting = app.staticTexts["timer-time-sensitive-setting"]
        let enabled = NSPredicate(format: "label == %@", "Time Sensitive on")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: enabled, object: setting)], timeout: 10),
                       .completed, setting.exists ? setting.label : "No setting")
    }
    #endif

    func testOpeningClearsEarlierDeliveredTimerAlerts() throws {
        continueAfterFailure = false
        let seed = try launchForTimerDelivery(arguments: ["--demo-timer-delivery-seed"])
        let list = seed.staticTexts["timer-delivered-alerts"]
        let hasBacklog = NSPredicate { _, _ in
            let count = self.timerDeliveryText(list).split(separator: " ").first.flatMap { Int($0) }
            return count.map { $0 >= 10 } ?? false
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: hasBacklog, object: nil)], timeout: 20),
                       .completed, timerDeliveryText(list))
        print("TIMER DELIVERY BEFORE OPENING \(timerDeliveryText(list))")
        seed.terminate()
        let app = try launchForTimerDelivery()
        assertTimerDelivery("None", in: app)
    }

    private func launchForTimerDelivery(
        language: String = "en", dark: Bool = false, arguments: [String] = []
    ) throws -> XCUIApplication {
        #if os(macOS)
        try XCTSkipUnless(Bundle(for: Self.self).bundleIdentifier == "com.yepengfan.yishi.merged-reminder-proof.uitests",
                          "Run with the isolated notification proof bundle identifier.")
        #endif
        let app = XCUIApplication()
        app.launchArguments = [
            "--demo-settings", "--demo-settings-short", "--demo-task-first-today", dark ? "--demo-dark" : "--demo-light",
            "--demo-settings-notifications", "--demo-recurring", "--demo-timer-delivery-probe",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN"
        ] + arguments
        #if os(iOS)
        app.launchArguments.append("--demo-no-live-activity")
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        allow.answerIfAsked(within: 8)
        #else
        app.launchMacUITest()
        #endif
        return app
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.debugDescription)
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    private func assertTimerDelivery(
        _ expected: String, in app: XCUIApplication, identifier: String = "timer-delivered-alerts", timeout: TimeInterval = 6
    ) {
        let list = app.staticTexts[identifier]
        let matches = NSPredicate { _, _ in self.timerDeliveryText(list) == expected }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: matches, object: nil)], timeout: timeout),
                       .completed, timerDeliveryText(list))
        print("TIMER DELIVERY \(identifier) \(timerDeliveryText(list))")
    }

    private func timerDeliveryText(_ list: XCUIElement) -> String {
        guard list.exists else { return "" }
        #if os(macOS)
        return (list.value as? String) ?? list.label
        #else
        return list.label
        #endif
    }
}
