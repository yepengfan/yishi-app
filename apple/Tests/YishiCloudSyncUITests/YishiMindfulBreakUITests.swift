#if os(iOS) && targetEnvironment(simulator)
import XCTest

@MainActor
final class YishiMindfulBreakUITests: XCTestCase {
    private let seededTimerID = "task-timer-11111111-1111-1111-1111-111111111111"

    func testAuthorizationDenied() {
        continueAfterFailure = false
        let app = launch()
        let toggle = openFocusSettings(in: app)
        XCTAssertEqual(toggle.value as? String, "0")
        if toggle.isEnabled {
            flip(toggle)
            authorize(false, in: app)
        }
        XCTAssertTrue(app.staticTexts["mindful-break-denied"].waitForExistence(timeout: 8))
        XCTAssertEqual(toggle.value as? String, "0")
        capture("en-light-health-denied", app.windows.firstMatch.screenshot())

        for (language, dark) in [("en", true), ("zh-Hans", false), ("zh-Hans", true)] {
            app.terminate()
            let localizedApp = launch(language: language, dark: dark)
            let localizedToggle = openFocusSettings(in: localizedApp, language: language)
            XCTAssertEqual(localizedToggle.value as? String, "0")
            XCTAssertTrue(localizedApp.staticTexts["mindful-break-denied"].exists)
            capture("\(appearance(language, dark))-health-denied", localizedApp.windows.firstMatch.screenshot())
        }
    }

    func testAutomaticBreakRecoversAndReplayDoesNotDuplicate() throws {
        continueAfterFailure = false
        let app = launch(arguments: ["--demo-health-replay", "--demo-health-probe", "--demo-settings-notifications"])
        enableHealth(in: app)
        let before = try samples(in: app)
        startFocus(in: app)
        allowNotifications()
        XCTAssertTrue(skip(in: app).waitForExistence(timeout: 15))
        XCUIDevice.shared.press(.home)

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let breakOver = springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "Break over")
        ).firstMatch
        XCTAssertTrue(breakOver.waitForExistence(timeout: 45), springboard.debugDescription)
        breakOver.tap()
        XCTAssertTrue(breakOverDial(in: app).waitForExistence(timeout: 8))
        closeTimer(in: app)
        _ = openFocusSettings(in: app)
        let recorded = try samples(in: app).filter { !before.contains($0) }
        let sample = try XCTUnwrap(recorded.first)
        XCTAssertEqual(recorded.count, 1)
        XCTAssertEqual(sample.duration, 300, accuracy: 0.1)
        app.terminate()

        let reopened = launch(arguments: ["--demo-health-probe"])
        XCTAssertEqual(openFocusSettings(in: reopened).value as? String, "1")
        let afterReplay = try samples(in: reopened).filter { !before.contains($0) }
        XCTAssertEqual(afterReplay, [sample])
    }

    func testEarlySkipRecordsActualTimeAndShortSkipWritesNothing() async throws {
        continueAfterFailure = false
        let app = launch(arguments: ["--demo-health-probe"])
        enableHealth(in: app)
        let before = try samples(in: app)

        startFocus(in: app)
        let skipBreak = skip(in: app)
        XCTAssertTrue(skipBreak.waitForExistence(timeout: 15))
        skipBreak.tap()
        XCTAssertTrue(breakOverDial(in: app).waitForExistence(timeout: 5))
        closeTimer(in: app)
        _ = openFocusSettings(in: app)
        XCTAssertEqual(try samples(in: app), before)

        startFocus(in: app, fromBreak: true)
        XCTAssertTrue(skipBreak.waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(9))
        skipBreak.tap()
        XCTAssertTrue(breakOverDial(in: app).waitForExistence(timeout: 5))
        closeTimer(in: app)
        _ = openFocusSettings(in: app)
        let new = try samples(in: app).filter { !before.contains($0) }
        let sample = try XCTUnwrap(new.first)
        XCTAssertEqual(new.count, 1)
        XCTAssertGreaterThanOrEqual(sample.duration, 60)
        XCTAssertLessThan(sample.duration, 300)
    }

    func testEnglishLight() async throws { try await captureAllowed(language: "en", dark: false) }
    func testEnglishDark() async throws { try await captureAllowed(language: "en", dark: true) }
    func testChineseLight() async throws { try await captureAllowed(language: "zh-Hans", dark: false) }
    func testChineseDark() async throws { try await captureAllowed(language: "zh-Hans", dark: true) }

    private func captureAllowed(language: String, dark: Bool) async throws {
        continueAfterFailure = false
        let taskTitle = language == "en" ? "Plan the week" : "规划本周"
        let app = launch(
            language: language, dark: dark, arguments: ["--demo-settings-notifications", "--demo-task-title=\(taskTitle)"]
        )
        let toggle = openFocusSettings(in: app, language: language)
        if toggle.value as? String == "1" { flip(toggle) }
        assertValue("0", of: toggle)
        capture("\(appearance(language, dark))-health-off", app.windows.firstMatch.screenshot())
        flip(toggle)
        authorize(true, in: app)
        assertValue("1", of: toggle)
        capture("\(appearance(language, dark))-health-on", app.windows.firstMatch.screenshot())

        startFocus(in: app, language: language)
        allowNotifications()
        let skipBreak = skip(in: app)
        XCTAssertTrue(skipBreak.waitForExistence(timeout: 15))
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let elements = springboard.descendants(matching: .any)
        let title = language == "en" ? "Break over" : "休息结束"
        let titleElement = elements.matching(NSPredicate(format: "label == %@", title)).firstMatch
        XCTAssertTrue(titleElement.waitForExistence(timeout: 48), springboard.debugDescription)
        // SpringBoard exposes the banner to accessibility before its entrance animation finishes.
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertTrue(titleElement.exists)
        XCTAssertTrue(elements.matching(NSPredicate(format: "label == %@", taskTitle)).firstMatch.exists,
                      springboard.debugDescription)
        capture("\(appearance(language, dark))-break-over-banner", XCUIScreen.main.screenshot())
        let healthCopy = elements.matching(NSPredicate(
            format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@",
            language == "en" ? "Recorded in Health" : "已记入健康", language == "en" ? "mindful minutes" : "正念"
        )).firstMatch
        XCTAssertFalse(healthCopy.exists, springboard.debugDescription)
    }

    private func enableHealth(in app: XCUIApplication) {
        let toggle = openFocusSettings(in: app)
        if toggle.value as? String == "0" {
            flip(toggle)
            authorize(true, in: app)
        }
        assertValue("1", of: toggle)
    }

    private func authorize(_ allow: Bool, in app: XCUIApplication) {
        let permission = app.buttons["UIA.Health.Allow.Button"].firstMatch
        guard permission.waitForExistence(timeout: 5) else { return }
        if allow {
            // Health localizes the data type inside the identifier. We request only one write permission.
            let mindfulMinutes = app.switches.matching(NSPredicate(
                format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@", "UIA.Health.Write.", ".SwitchCell.Switch"
            )).firstMatch
            XCTAssertTrue(mindfulMinutes.exists, app.debugDescription)
            if mindfulMinutes.value as? String == "0" { flip(mindfulMinutes) }
            permission.tap()
        } else {
            app.buttons["UIA.Health.DoNotAllow.Button"].tap()
            let confirmation = app.alerts.buttons.firstMatch
            if confirmation.waitForExistence(timeout: 4) { confirmation.tap() }
        }
    }

    private func launch(language: String = "en", dark: Bool = false, arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--demo-settings", "--demo-health", "--demo-task-first-today", "--demo-no-live-activity",
            dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ] + arguments
        app.launch()
        XCTAssertTrue(app.buttons[seededTimerID].waitForExistence(timeout: 8), app.debugDescription)
        return app
    }

    private func openFocusSettings(in app: XCUIApplication, language: String = "en") -> XCUIElement {
        let settings = language == "en" ? "Settings" : "设置"
        app.tabBars.buttons[settings].firstMatch.tap()
        let link = app.descendants(matching: .any)["focus-settings-link"].firstMatch
        if !link.exists {
            let back = app.navigationBars.buttons[settings].firstMatch
            if back.exists { back.tap() }
        }
        XCTAssertTrue(link.waitForExistence(timeout: 6), app.debugDescription)
        link.tap()
        let toggle = app.switches["mindful-break-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 6), app.debugDescription)
        return toggle
    }

    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
    }

    private func assertValue(_ value: String, of toggle: XCUIElement) {
        let predicate = NSPredicate(format: "value == %@", value)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 8), .completed, toggle.debugDescription)
    }

    private func startFocus(in app: XCUIApplication, language: String = "en", fromBreak: Bool = false) {
        app.tabBars.buttons[language == "en" ? "Tasks" : "任务"].firstMatch.tap()
        let timer = app.buttons[fromBreak ? "mini-timer-open" : seededTimerID].firstMatch
        XCTAssertTrue(timer.waitForExistence(timeout: 8), app.debugDescription)
        if fromBreak {
            XCTAssertEqual(timer.value as? String, "Break over. Remaining time: 0 seconds")
            XCTAssertFalse(app.buttons[seededTimerID].exists)
        }
        timer.tap()
        app.buttons["focus-control-play.fill"].tap()
    }

    private func closeTimer(in app: XCUIApplication) {
        let collapse = app.buttons["collapse-timer"].firstMatch
        XCTAssertTrue(collapse.waitForExistence(timeout: 5), app.debugDescription)
        collapse.tap()
    }

    private func skip(in app: XCUIApplication) -> XCUIElement { app.buttons["focus-control-forward.end"] }

    private func breakOverDial(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["focus-break-over"].firstMatch
    }

    private func allowNotifications() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons.matching(
            NSPredicate(format: "label IN %@", ["Allow", "允许"])
        ).firstMatch
        if allow.waitForExistence(timeout: 4) { allow.tap() }
    }

    private func appearance(_ language: String, _ dark: Bool) -> String {
        "\(language)-\(dark ? "dark" : "light")"
    }

    private func capture(_ name: String, _ image: XCUIScreenshot) {
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private struct Sample: Equatable {
        let id: String
        let start: TimeInterval
        let end: TimeInterval
        var duration: TimeInterval { end - start }
    }

    private func samples(in app: XCUIApplication) throws -> [Sample] {
        let report = app.staticTexts["mindful-break-samples"]
        XCTAssertTrue(report.waitForExistence(timeout: 8))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", "Loading"), object: report)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
        if report.label == "No samples" { return [] }
        return try report.label.split(separator: ";").map { entry in
            let fields = entry.split(separator: "|")
            XCTAssertEqual(fields.count, 5, report.label)
            let id = String(fields[0])
            XCTAssertTrue(id.hasPrefix("yishi.break."), id)
            XCTAssertNotNil(UUID(uuidString: String(id.dropFirst("yishi.break.".count))))
            XCTAssertEqual(fields[1], "1")
            XCTAssertEqual(fields[2], "0")
            return Sample(id: id, start: try XCTUnwrap(Double(fields[3])), end: try XCTUnwrap(Double(fields[4])))
        }
    }
}
#endif
