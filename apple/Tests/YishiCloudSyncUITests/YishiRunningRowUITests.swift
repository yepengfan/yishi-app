import XCTest

@MainActor
extension XCUIApplication {
    /// Running rows and the tab bar accessory show only the countdown. The timer page owns pause and resume.
    func assertNoCompactPauseButton(file: StaticString = #filePath, line: UInt = #line) {
        let pause = buttons.matching(NSPredicate(
            format: "(identifier CONTAINS %@ AND identifier ENDSWITH %@) OR label IN %@",
            "timer", "-toggle", ["Pause", "Resume", "暂停", "继续"]
        ))
        XCTAssertEqual(pause.count, 0, pause.debugDescription, file: file, line: line)
    }

    /// Opens the timer page from its countdown, pauses or resumes there, and goes back.
    func setTimerPaused(_ paused: Bool, from countdown: XCUIElement, onPage: () -> Void = {}) {
        press(countdown)
        let pause = buttons["focus-control-pause.fill"].firstMatch
        let play = buttons["focus-control-play.fill"].firstMatch
        press(paused ? pause : play)
        XCTAssertTrue((paused ? play : pause).waitForExistence(timeout: 5))
        onPage()
        closeTimerPage()
    }

    func closeTimerPage() {
        let collapse = buttons["collapse-timer"].firstMatch
        press(collapse)
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5))
    }

    private func press(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), element.debugDescription)
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }
}

/// A running row shows only its countdown, and the timer page owns pause and stop.
extension YishiTaskFirstUITests {
    func testPauseAndResumeFromTheRunningCountdownEnglish() { checkPauseAndResume(language: "en", dark: false) }
    func testPauseAndResumeFromTheRunningCountdownChinese() { checkPauseAndResume(language: "zh-Hans", dark: true) }

    private func checkPauseAndResume(language: String, dark: Bool) {
        let app = launch(language: language, dark: dark, arguments: ["--demo-morning"])
        let timer = app.buttons["task-timer-\(report)"]
        show(timer, in: app)
        tap(timer)
        tap(app.buttons["focus-control-play.fill"])
        app.closeTimerPage()
        #if os(macOS)
        let countdown = timer
        #else
        let countdown = app.buttons["mini-timer-open"].firstMatch
        #endif
        let row = app.descendants(matching: .any)["task-row-\(report)"].firstMatch
        let details = app.buttons["task-details-\(report)"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        XCTAssertTrue(details.label.contains(language == "en" ? "In progress" : "进行中"), details.debugDescription)
        app.assertNoCompactPauseButton()
        let frames = [row.frame, countdown.frame]

        app.setTimerPaused(true, from: countdown)
        let pausedText = language == "en" ? "Paused" : "已暂停"
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        XCTAssertTrue(details.label.contains(pausedText), details.debugDescription)
        XCTAssertTrue((countdown.value as? String)?.hasPrefix(pausedText) == true, countdown.debugDescription)
        XCTAssertEqual([row.frame, countdown.frame], frames)
        app.assertNoCompactPauseButton()
        capture("Paused from the page \(language)", app)

        app.setTimerPaused(false, from: countdown)
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        XCTAssertFalse(details.label.contains(pausedText), details.debugDescription)
        XCTAssertFalse((countdown.value as? String)?.contains(pausedText) == true, countdown.debugDescription)
        XCTAssertEqual([row.frame, countdown.frame], frames)
        capture("Resumed from the page \(language)", app)
    }

    func testRunningSuggestedQueueItemShowsOnlyItsCountdown() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-morning", "--demo-scroll-candidates"])
        let suggestions = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Start focusing on "))
        show(suggestions.firstMatch, in: app)
        let play = suggestions.element(boundBy: 1).frame
        tap(suggestions.firstMatch)
        tap(app.buttons["focus-control-play.fill"])
        app.closeTimerPage()
        #if os(macOS)
        let countdown = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "planning-queue-timer-")).firstMatch
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        assertLinesUp(countdown.frame, withPlayButton: play)
        #else
        let countdown = app.buttons["mini-timer-open"].firstMatch
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(play.height, 0)
        #endif
        app.assertNoCompactPauseButton()
        capture("Suggested queue item running", app)
        app.setTimerPaused(true, from: countdown)
        XCTAssertTrue(app.staticTexts["Paused"].firstMatch.waitForExistence(timeout: 5))
        capture("Suggested queue item paused", app)
    }

    #if os(macOS)
    func testRunningCountdownLinesUpWithThePlayButtonsBelow() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-morning"])
        let timer = app.buttons["task-timer-\(report)"]
        show(timer, in: app)
        tap(timer)
        tap(app.buttons["focus-control-play.fill"])
        app.closeTimerPage()
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        assertLinesUp(timer.frame, withPlayButton: app.buttons["task-timer-\(nextTask)"].frame)
    }

    private func assertLinesUp(_ countdown: CGRect, withPlayButton play: CGRect) {
        XCTAssertEqual(countdown.height, play.height, accuracy: 0.5)
        XCTAssertEqual(countdown.maxX, play.maxX, accuracy: 0.5)
        XCTAssertGreaterThan(countdown.width, play.width)
    }
    #else
    func testWholeBarOpensTheTimer() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-morning"])
        let timer = app.buttons["task-timer-\(report)"]
        let mini = app.buttons["mini-timer-open"].firstMatch
        let pause = app.buttons["focus-control-pause.fill"].firstMatch
        show(timer, in: app)
        tap(timer)
        tap(app.buttons["focus-control-play.fill"])
        app.closeTimerPage()
        XCTAssertTrue(mini.waitForExistence(timeout: 5))
        // The expanded bar is centered, so the leading margin gives its trailing edge.
        let trailing = app.frame.maxX - (mini.frame.minX - app.frame.minX)
        assertOpens(pause, tappingAt: CGPoint(x: trailing - 24, y: mini.frame.midY), in: app)

        minimizeTabBar(in: app, mini: mini)
        capture("Minimized bar", app)
        assertOpens(pause, tappingAt: CGPoint(x: trailing - 24, y: mini.frame.midY), in: app)
    }

    private func assertOpens(_ pause: XCUIElement, tappingAt point: CGPoint, in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - app.frame.minX, dy: point.y - app.frame.minY)).tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 5), "The bar at \(point) should open the timer page.")
        app.closeTimerPage()
    }
    #endif
}
