#if os(iOS)
import XCTest

/// Three times the speed of a normal swipe. iOS never begins to close the page then, see `MissedSwipeDown`.
private let fastSwipe = XCUIGestureVelocity(rawValue: 2250)

extension YishiTaskFirstUITests {
    func testFastSwipeDownClosesTheTimer() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-morning"])
        let collapse = app.buttons["collapse-timer"]
        let mini = app.buttons["mini-timer-open"].firstMatch
        let rowTimer = app.buttons["task-timer-\(report)"]
        show(rowTimer, in: app)
        tap(rowTimer)
        XCTAssertTrue(collapse.waitForExistence(timeout: 5))
        // Above the dial, because a finger on the dial sets the minutes.
        dragTimer(in: app, from: 0.17, to: 0.43, velocity: fastSwipe)
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5), "The page of an unstarted timer stayed open.")
        XCTAssertFalse(mini.exists, "Closing the page drops a timer that was not started, as the button does.")

        tap(rowTimer)
        tap(app.buttons["focus-control-play.fill"])
        let pause = app.buttons["focus-control-pause.fill"]
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        dragTimer(in: app, from: 0.48, to: 0.74, velocity: fastSwipe)
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5), "The page of a running timer stayed open.")
        XCTAssertTrue(mini.waitForExistence(timeout: 5))

        // The finger lifts so near to the button that a press alone would still pause the timer.
        tap(mini)
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        let pauseY = (pause.frame.minY + 12 - app.frame.minY) / app.frame.height
        let pauseX = (pause.frame.midX - app.frame.minX) / app.frame.width
        dragTimer(in: app, from: pauseY, to: pauseY + 118 / app.frame.height, horizontalPosition: pauseX, velocity: fastSwipe)
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5), "The swipe that began on a button was lost.")
        tap(mini)
        XCTAssertTrue(pause.waitForExistence(timeout: 5), "The timer must still run.")
    }

    func testFastSwipesThatKeepTheTimerOpen() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-morning"])
        let collapse = app.buttons["collapse-timer"]
        let rowTimer = app.buttons["task-timer-\(report)"]
        show(rowTimer, in: app)
        tap(rowTimer)
        XCTAssertTrue(collapse.waitForExistence(timeout: 5))

        let dial = app.descendants(matching: .any)["focus-dial"].firstMatch
        let preset = dial.value as? String
        dragTimer(in: app, from: 0.34, to: 0.56, horizontalPosition: 0.8, velocity: fastSwipe)
        XCTAssertTrue(becomesTrue(within: 3) { dial.value as? String != preset }, "The dial did not turn.")
        assertStaysOpen(collapse, "Turning the dial closed the page.")

        let ribbonY = (collapse.frame.midY - app.frame.minY) / app.frame.height
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: ribbonY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: ribbonY + 0.02))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: fastSwipe, thenHoldForDuration: 0)
        let returnToNow = app.buttons["Return to Now"]
        XCTAssertTrue(returnToNow.waitForExistence(timeout: 5), "The calendar strip did not scroll.")
        assertStaysOpen(collapse, "A swipe along the calendar strip closed the page.")
    }

    private func assertStaysOpen(_ collapse: XCUIElement, _ message: String) {
        XCTAssertFalse(collapse.waitForNonExistence(timeout: 1), message)
        XCTAssertTrue(collapse.isHittable, message)
    }
}
#endif
