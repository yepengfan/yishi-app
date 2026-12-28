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
        guard language == "en" else { return }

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
        showSuggestions(in: app)
        capture("Suggested queue item running", app)
        app.setTimerPaused(true, from: countdown)
        XCTAssertTrue(app.staticTexts["Paused"].firstMatch.waitForExistence(timeout: 5))
        showSuggestions(in: app)
        capture("Suggested queue item paused", app)
    }

    /// The Mac list starts at the top again after the timer page.
    private func showSuggestions(in app: XCUIApplication) {
        #if os(macOS)
        app.mainTestWindow.scrollViews["task-planning-scroll"].scroll(byDeltaX: 0, deltaY: -1_000)
        #endif
    }

    #if os(macOS)
    func testRunningCountdownLinesUpWithThePlayButtonsBelow() throws {
        let app = launch(language: "en", dark: false, arguments: ["--demo-morning"])
        let timers = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "task-timer-"))
        XCTAssertTrue(timers.firstMatch.waitForExistence(timeout: 5))
        let running = app.buttons["task-timer-\(nextTask)"]
        let below = try XCTUnwrap(timers.allElementsBoundByIndex.first { $0.frame.minY > running.frame.maxY }).identifier
        try assertClearCapsule(running, linesUpWith: app.buttons[below], in: app)
    }

    func testFirstCardCountdownTakesThePlaceOfItsPlayButton() throws {
        let app = launch(language: "en", dark: false, arguments: ["--demo-morning"])
        let timer = app.buttons["task-timer-\(report)"]
        try assertClearCapsule(timer, linesUpWith: timer, in: app)
    }

    private func assertClearCapsule(_ timer: XCUIElement, linesUpWith play: XCUIElement, in app: XCUIApplication) throws {
        show(timer, in: app)
        let playFrame = play.frame
        tap(timer)
        tap(app.buttons["focus-control-play.fill"])
        app.closeTimerPage()
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        assertLinesUp(timer.frame, withPlayButton: playFrame)
        // The accent belongs to the digits. The glass stays clear, like the quiet play buttons.
        try assertTimerAccent(timer, within: 0.01...0.2)
        app.setTimerPaused(true, from: timer)
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        try assertTimerAccent(timer, within: 0.01...0.2)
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

#if DEBUG
extension YishiTaskFirstUITests {
    func testRunningOnceEnglishLight() { checkRunningOnceFixture(language: "en", dark: false) }
    func testRunningOnceChineseDark() { checkRunningOnceFixture(language: "zh-Hans", dark: true) }

    /// Two starts per timer state, because the fixture runs a task or, when it opens on Queue, a queue item. Each start
    /// then visits every page of its item. The checks of one state do not depend on those of another, so a failure does
    /// not stop the test.
    private func checkRunningOnceFixture(language: String, dark: Bool) {
        for state in RunningOnceState.all {
            let suffix = "\(state.phase) \(language)-\(dark ? "dark" : "light")"
            let start = { (tab: String) in
                let app = self.launch(language: language, dark: dark, arguments: [
                    "--demo-running-once=\(state.phase)", "--demo-tab=\(tab)",
                ])
                self.continueAfterFailure = true
                return app
            }
            checkRunningTask(state, english: language == "en", suffix: suffix, in: start("schedule"))
            checkRunningQueueItem(state, english: language == "en", suffix: suffix, in: start("queue"))
        }
    }

    private func checkRunningTask(_ state: RunningOnceState, english: Bool, suffix: String, in app: XCUIApplication) {
        #if os(iOS)
        checkScheduleBar(state, english: english, suffix: suffix, in: app)
        tap(app.tabBars.buttons[english ? "Tasks" : "任务"].firstMatch)
        #else
        tap(app.descendants(matching: .any)["sidebar-tasks"].firstMatch)
        #endif
        checkRunningOnce(state, "task-details-\(report)", "task-timer-\(report)", english: english, in: app)
        capture("Running once tasks \(suffix)", app)
        captureTimerPage(state, suffix: suffix, in: app)
        #if os(iOS)
        minimizeTabBar(in: app, mini: app.buttons["mini-timer-open"].firstMatch)
        capture("Running once tasks inline \(suffix)", app)
        #endif
    }

    private func checkRunningQueueItem(_ state: RunningOnceState, english: Bool, suffix: String, in app: XCUIApplication) {
        let head = "B1000002-0000-0000-0000-000000000002"
        checkRunningOnce(state, "queue-head-details-\(head)", "queue-head-timer-\(head)", english: english, in: app)
        capture("Running once queue \(suffix)", app)
        let reading = app.buttons[english ? "Open queue Reading" : "打开队列 读书"].firstMatch
        show(reading, in: app)
        tap(reading)
        checkRunningOnce(
            state, "queue-item-details-\(head)", "queue-item-timer-\(head)", english: english, inSheet: true, in: app
        )
        capture("Running once queue-detail \(suffix)", app)
        #if os(iOS)
        tap(app.buttons[english ? "Done" : "完成"].firstMatch)
        #endif
        if state.phase == "break-over" { startNextFocus(suffix: suffix, in: app) }
    }

    /// The running row says its state once, and only one control on the page shows the countdown.
    private func checkRunningOnce(
        _ state: RunningOnceState, _ detailsID: String, _ timerID: String, english: Bool, inSheet: Bool = false,
        in app: XCUIApplication
    ) {
        let details = app.descendants(matching: .any)[detailsID].firstMatch
        show(details, in: app)
        let status = state.phase == "paused" ? (english ? "Paused" : "已暂停") : (english ? "In progress" : "进行中")
        let mini = app.buttons["mini-timer-open"].firstMatch
        #if os(macOS)
        let mark = app.staticTexts[status].firstMatch
        XCTAssertTrue(details.label.contains(status) || mark.exists, details.debugDescription)
        let (control, expected) = (app.buttons[timerID], english ? state.mac.en : state.mac.zh)
        XCTAssertFalse(mini.exists)
        #else
        XCTAssertTrue(details.label.contains(status), details.debugDescription)
        let (control, expected) = (mini, english ? state.phone.en : state.phone.zh)
        XCTAssertFalse(app.buttons[timerID].exists)
        #endif
        app.assertNoCompactPauseButton()
        #if os(iOS)
        // The queue detail sheet covers the bar.
        if inSheet { return }
        #endif
        XCTAssertTrue(control.waitForExistence(timeout: 5))
        XCTAssertEqual(control.label, english ? "Open timer" : "打开计时器")
        XCTAssertEqual(control.value as? String, expected)
    }

    /// The next focus takes the focus color back.
    private func startNextFocus(suffix: String, in app: XCUIApplication) {
        #if os(macOS)
        let countdown = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "queue-item-timer-")).firstMatch
        #else
        let countdown = app.buttons["mini-timer-open"].firstMatch
        #endif
        tap(countdown)
        tap(app.buttons["focus-control-play.fill"])
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].waitForExistence(timeout: 5))
        capture("Next focus on the timer page \(suffix)", app)
        app.closeTimerPage()
        capture("Next focus after the timer page \(suffix)", app)
    }

    /// The timer page in the same state.
    private func captureTimerPage(_ state: RunningOnceState, suffix: String, in app: XCUIApplication) {
        #if os(macOS)
        let countdown = app.buttons["task-timer-\(report)"].firstMatch
        #else
        let countdown = app.buttons["mini-timer-open"].firstMatch
        #endif
        tap(countdown)
        XCTAssertTrue(app.buttons["collapse-timer"].firstMatch.waitForExistence(timeout: 5))
        capture("Timer page \(suffix)", app)
        app.closeTimerPage()
    }

    #if os(iOS)
    /// The ring in the bar on Schedule. Pause and resume keep its countdown.
    private func checkScheduleBar(_ state: RunningOnceState, english: Bool, suffix: String, in app: XCUIApplication) {
        let mini = app.buttons["mini-timer-open"].firstMatch
        XCTAssertTrue(mini.waitForExistence(timeout: 8))
        let value = english ? state.phone.en : state.phone.zh
        XCTAssertEqual(mini.value as? String, value)
        app.assertNoCompactPauseButton()
        capture("Schedule ring \(suffix)", app)
        guard state.phase == "focus" else { return }
        app.setTimerPaused(true, from: mini)
        XCTAssertTrue(mini.waitForExistence(timeout: 5))
        XCTAssertEqual(mini.value as? String, english ? "Paused. \(value)" : "已暂停。\(value)")
        capture("Schedule ring paused from \(suffix)", app)
        app.setTimerPaused(false, from: mini)
        XCTAssertTrue(mini.waitForExistence(timeout: 5))
        XCTAssertEqual(mini.value as? String, value)
    }
    #endif

    /// One fixture phase and the countdown value VoiceOver reads for it on each platform.
    private struct RunningOnceState {
        let phase: String
        let mac: (en: String, zh: String)
        let phone: (en: String, zh: String)

        static let all = [
            Self(phase: "focus", mac: ("15:00", "15:00"),
                 phone: ("Remaining time: 15 minutes", "剩余时间：15分钟")),
            Self(phase: "paused", mac: ("Paused. 15:00", "已暂停。15:00"),
                 phone: ("Paused. Remaining time: 15 minutes", "已暂停。剩余时间：15分钟")),
            Self(phase: "break", mac: ("04:00", "04:00"),
                 phone: ("Remaining time: 4 minutes", "剩余时间：4分钟")),
            Self(phase: "overrun", mac: ("05:00", "05:00"),
                 phone: ("Remaining time: 0 seconds. Overtime: 5 minutes", "剩余时间：0秒钟。已超出：5分钟")),
            Self(phase: "break-over", mac: ("Break over", "休息结束"),
                 phone: ("Break over. Remaining time: 0 seconds", "休息结束。剩余时间：0秒钟"))
        ]
    }
}
#endif
