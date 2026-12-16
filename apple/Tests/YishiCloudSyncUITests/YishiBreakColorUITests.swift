import XCTest

@MainActor
final class YishiBreakColorUITests: XCTestCase {
    func testEnglishLight() { captureTimerStates(language: "en", dark: false) }
    func testEnglishDark() { captureTimerStates(language: "en", dark: true) }
    func testChineseLight() { captureTimerStates(language: "zh-Hans", dark: false) }
    func testChineseDark() { captureTimerStates(language: "zh-Hans", dark: true) }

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
        let miniToggle = app.descendants(matching: .any)["mini-timer-toggle"].firstMatch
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
        let isCountingDown = NSPredicate(format: "value MATCHES %@", "[0-9]+:[0-9]{2}")
        XCTAssertTrue(isCountingDown.evaluate(with: miniTimer), miniTimer.debugDescription)
        XCTAssertFalse(miniToggle.exists)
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
        XCTAssertTrue(miniToggle.waitForExistence(timeout: 8))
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
