import XCTest

@MainActor
final class YishiBreakColorUITests: XCTestCase {
    func testEnglishLight() { captureTimerStates(language: "en", dark: false) }
    func testEnglishDark() { captureTimerStates(language: "en", dark: true) }
    func testChineseLight() { captureTimerStates(language: "zh-Hans", dark: false) }
    func testChineseDark() { captureTimerStates(language: "zh-Hans", dark: true) }

    #if os(iOS)
    func testCompactRingEnglishLight() { captureCompactRing(language: "en", dark: false) }
    func testCompactRingEnglishDark() { captureCompactRing(language: "en", dark: true) }
    func testCompactRingChineseLight() { captureCompactRing(language: "zh-Hans", dark: false) }
    func testCompactRingChineseDark() { captureCompactRing(language: "zh-Hans", dark: true) }

    func testCompactRingPauseResumeWhileRunning() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--demo-settings", "--demo-tab=focus", "--demo-light", "--demo-no-live-activity",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_AU",
        ]
        app.launch()
        activate(app.buttons["focus-control-play.fill"].firstMatch)
        activate(app.buttons["collapse-timer"].firstMatch)
        let mini = app.buttons["mini-timer-open"].firstMatch
        XCTAssertTrue(mini.waitForExistence(timeout: 8))
        app.assertNoCompactPauseButton()
        XCTContext.runActivity(named: "Compact ring counts down, pauses and resumes") { _ in
            let running = mini.value as? String
            waitForReadoutChange(in: mini, from: running)
            app.setTimerPaused(true, from: mini)
            XCTAssertTrue(mini.waitForExistence(timeout: 5))
            let paused = mini.value as? String
            XCTAssertTrue(paused?.hasPrefix("Paused. Remaining time") == true, mini.debugDescription)
            capture("ring-live-paused", window: app.windows.firstMatch)
            XCTAssertEqual(mini.value as? String, paused)
            app.setTimerPaused(false, from: mini)
            XCTAssertTrue(mini.waitForExistence(timeout: 5))
            let resumed = mini.value as? String
            XCTAssertTrue(resumed?.hasPrefix("Remaining time") == true, mini.debugDescription)
            waitForReadoutChange(in: mini, from: resumed)
            capture("ring-live-resumed", window: app.windows.firstMatch)
        }
    }

    private func waitForReadoutChange(in mini: XCUIElement, from previous: String?) {
        let changes = NSPredicate { _, _ in
            guard let current = mini.value as? String else { return false }
            return previous != current
        }
        let expectation = XCTNSPredicateExpectation(predicate: changes, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
    }

    private func captureCompactRing(language: String, dark: Bool) {
        continueAfterFailure = false
        let app = XCUIApplication()
        let mini = app.buttons["mini-timer-open"].firstMatch
        let chinese = language == "zh-Hans"
        let variant = "\(language)-\(dark ? "dark" : "light")"
        for phase in ["focus", "break", "overrun", "break-over"] {
            app.launchArguments = [
                "--seed-demo", "--demo-running-once=\(phase)", "--demo-tab=schedule", "--demo-no-live-activity",
                dark ? "--demo-dark" : "--demo-light",
                "-AppleLanguages", "(\(language))", "-AppleLocale", chinese ? "zh_CN" : "en_AU",
            ]
            app.launch()
            XCTAssertTrue(mini.waitForExistence(timeout: 8))
            let value = mini.value as? String ?? ""
            XCTAssertTrue(value.contains(chinese ? "剩余时间" : "Remaining time"), value)
            if phase == "overrun" {
                XCTAssertTrue(value.contains(chinese ? "已超出" : "Overtime"), value)
                XCTAssertTrue(value.contains(chinese ? "0秒" : "0 seconds"), value)
            }
            if phase == "break-over" {
                XCTAssertTrue(value.contains(chinese ? "休息结束" : "Break over"), value)
            }
            app.assertNoCompactPauseButton()
            capture("ring-\(variant)-\(phase)", window: app.windows.firstMatch)
            if phase == "focus" {
                app.setTimerPaused(true, from: mini)
                XCTAssertTrue(mini.waitForExistence(timeout: 5))
                XCTAssertEqual(mini.value as? String, chinese ? "已暂停。\(value)" : "Paused. \(value)")
                capture("ring-\(variant)-paused", window: app.windows.firstMatch)
                app.setTimerPaused(false, from: mini)
                XCTAssertTrue(mini.waitForExistence(timeout: 5))
                XCTAssertEqual(mini.value as? String, value)
            }
            app.terminate()
        }
    }
    #endif

    private func captureTimerStates(language: String, dark: Bool) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--demo-settings", "--demo-tab=focus", "--demo-preset=2", "--demo-no-live-activity",
            dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ]
        #if os(macOS)
        app.launchMacUITest()
        let window = app.mainTestWindow
        #else
        app.launch()
        let window = app.windows.firstMatch
        #endif
        let variant = "\(language)-\(dark ? "dark" : "light")"
        let play = app.buttons["focus-control-play.fill"].firstMatch
        let pause = app.buttons["focus-control-pause.fill"].firstMatch
        let skipBreak = app.buttons["focus-control-forward.end"].firstMatch
        let breakOver = app.descendants(matching: .any)["focus-break-over"].firstMatch
        #if os(iOS)
        let collapse = app.buttons["collapse-timer"].firstMatch
        let miniTimer = app.descendants(matching: .any)["mini-timer-open"].firstMatch
        #endif

        activate(play)
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        capture("\(variant)-focus-running", window: window)

        XCTAssertTrue(skipBreak.waitForExistence(timeout: 25))
        // The break control appears before the 0.5-second accent transition finishes.
        let accentSettled = expectation(description: "Break accent transition has settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { accentSettled.fulfill() }
        wait(for: [accentSettled], timeout: 3)
        capture("\(variant)-break-running", window: window)
        #if os(iOS)
        activate(collapse)
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5), app.debugDescription)
        if !miniTimer.waitForExistence(timeout: 8) {
            capture("\(variant)-after-collapse", window: window)
            XCTFail("Expected a mini timer after collapse. \(app.debugDescription)")
            return
        }
        let remaining = language == "en" ? "Remaining time" : "剩余时间"
        XCTAssertTrue((miniTimer.value as? String)?.contains(remaining) == true, miniTimer.debugDescription)
        app.assertNoCompactPauseButton()
        capture("\(variant)-break-mini", window: window)
        activate(miniTimer)
        #endif

        XCTAssertTrue(breakOver.waitForExistence(timeout: 50))
        capture("\(variant)-break-over", window: window)
        activate(play)
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        capture("\(variant)-next-focus", window: window)
        #if os(iOS)
        activate(collapse)
        XCTAssertTrue(miniTimer.waitForExistence(timeout: 8))
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5))
        app.assertNoCompactPauseButton()
        capture("\(variant)-next-focus-mini", window: window)
        #endif
    }

    private func activate(_ button: XCUIElement) {
        XCTAssertTrue(button.waitForExistence(timeout: 8), button.debugDescription)
        #if os(macOS)
        XCUIApplication().activate()
        button.click()
        #else
        button.tap()
        #endif
    }

    private func capture(_ name: String, window: XCUIElement) {
        let attachment = XCTAttachment(screenshot: window.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
