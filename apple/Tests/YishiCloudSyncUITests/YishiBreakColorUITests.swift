import XCTest

@MainActor
final class YishiBreakColorUITests: XCTestCase {
    #if os(iOS)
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

    #endif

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
