import XCTest

@MainActor
final class YishiTaskFirstUITests: XCTestCase {
    let report = "11111111-1111-1111-1111-111111111111"
    let nextTask = "22222222-2222-2222-2222-222222222222"

    func testEnglishLight() throws { try runFlow(language: "en", dark: false) }
    func testEnglishDark() throws { try runFlow(language: "en", dark: true) }
    func testChineseLight() throws { try runFlow(language: "zh-Hans", dark: false) }
    func testChineseDark() throws { try runFlow(language: "zh-Hans", dark: true) }

    #if targetEnvironment(simulator) && !DEBUG
    func testReleaseSeedArgumentKeepsSavedTask() throws {
        let bundleIdentifier = "com.yepengfan.yishi.launch-regression"
        try XCTSkipUnless(
            Bundle(for: Self.self).bundleIdentifier == "\(bundleIdentifier).uitests",
            "Run against the isolated Release simulator app."
        )
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundleIdentifier)
        let title = "Saved task \(UUID().uuidString.prefix(8))"
        let point = app.buttons["Radar point: \(title)"]
        app.launchArguments = ["-AppleLanguages", "(en)"]
        app.launch()
        tap(app.buttons["New Task"].firstMatch)
        let titleField = app.descendants(matching: .any)["task-detail-title"].firstMatch
        tap(titleField)
        titleField.typeText(title)
        tap(app.buttons["task-detail-save"].firstMatch)
        XCTAssertTrue(point.waitForExistence(timeout: 5), "The test task should be visible after saving.")

        app.terminate()
        app.launchArguments += ["--seed-demo", "--demo-tab=queue"]
        app.launchEnvironment["YISHI_SEED_DEMO"] = "YES"
        app.launch()
        XCTAssertTrue(point.waitForExistence(timeout: 5), "Demo launch inputs must leave the saved task visible.")
    }
    #endif

    func testQueueHeadTimerUsesQuietGlass() throws {
        let app = launch(language: "en", dark: false, arguments: ["--demo-tab=queue"])
        let firstTimer = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "queue-head-timer-")).firstMatch
        show(firstTimer, in: app)
        let timer = app.buttons[firstTimer.identifier]
        let toggle = app.buttons["\(timer.identifier)-toggle"]
        let mini = app.buttons["mini-timer-open"].firstMatch
        capture("22 Queue head play", app)
        try assertTimerAccent(timer, within: 0.01...0.2)
        activate(timer)
        tap(app.buttons["focus-control-play.fill"])
        collapseTimer(app.buttons["collapse-timer"], in: app)
        #if os(macOS)
        let readout = timer
        show(timer, in: app)
        XCTAssertTrue(toggle.exists)
        XCTAssertFalse(mini.exists)
        #else
        let readout = mini
        XCTAssertTrue(mini.waitForExistence(timeout: 5))
        XCTAssertFalse(timer.exists)
        XCTAssertFalse(toggle.exists)
        #endif
        let initialTime = try XCTUnwrap(readout.value as? String)
        XCTAssertNotNil(initialTime.wholeMatch(of: readout == mini ? /Remaining time: .+/ : /[0-9]{1,2}:[0-9]{2}/))
        let countdownTicks = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND value != %@", initialTime), object: readout
        )
        XCTAssertEqual(XCTWaiter.wait(for: [countdownTicks], timeout: 5), .completed)
        capture("23 Queue head timing", app)
    }

    #if os(iOS)
    func testRadarKeepsExactImportanceWhenCurrentTierIsSelected() {
        continueAfterFailure = false
        let app = launchRadar(language: "en", dark: false, arguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        let dot = app.buttons["Radar point: Finalize DynamoDB single-table design"]
        let reference = app.buttons["Radar point: Review and submit expense receipts"]
        XCTAssertTrue(dot.waitForExistence(timeout: 5))
        let offset = dot.frame.midY - reference.frame.midY
        dot.press(forDuration: 0.65)
        let critical = app.buttons["Critical"].firstMatch
        XCTAssertTrue(critical.waitForExistence(timeout: 3))
        capture("21 Radar importance picker", app)
        activate(critical)
        XCTAssertTrue(critical.waitForNonExistence(timeout: 3))
        XCTAssertEqual(dot.frame.midY - reference.frame.midY, offset, accuracy: 0.5)
    }

    func testRadarSwipeDoesNotChangeTaskImportance() throws {
        continueAfterFailure = false
        let app = launchRadar(language: "en", dark: false, arguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        let dot = app.buttons["Radar point: Review and submit expense receipts"]
        let reference = app.descendants(matching: .any)["task-priority-header"].firstMatch
        XCTAssertTrue(dot.waitForExistence(timeout: 5) && reference.waitForExistence(timeout: 5))
        let quadrant = try XCTUnwrap(dot.value as? String)
        XCTAssertTrue(quadrant.hasPrefix("Q3"))
        let initialY = reference.frame.midY
        let start = dot.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -120)))
        capture("20 Scrolled from radar dot", app)
        let moved = NSPredicate { _, _ in reference.frame.midY < initialY - 50 }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: moved, object: nil)], timeout: 4),
                       .completed)
        XCTAssertEqual(dot.value as? String, quadrant)

        app.swipeDown()
        XCTAssertTrue(dot.isHittable)
        dot.press(forDuration: 0.65)
        tap(app.buttons["Important"].firstMatch)
        let changed = NSPredicate { _, _ in (dot.value as? String)?.hasPrefix("Q1") == true }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: changed, object: nil)], timeout: 4),
                       .completed)
    }
    #endif

    func testTimerRowAtCurrentTextSize() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let leadingTimer = app.buttons["task-timer-\(report)"]
        let row = app.descendants(matching: .any)["task-row-\(report)"].firstMatch
        showLeadingTimer(leadingTimer, in: app)
        let idleTop = row.frame.minY
        activate(leadingTimer)
        tap(app.buttons["focus-control-play.fill"])
        collapseTimer(app.buttons["collapse-timer"], in: app)
        show(app.buttons["task-details-\(report)"], in: app)
        assertRunningTask(row, in: app)
        XCTAssertEqual(row.frame.minY, idleTop, accuracy: 1)
        capture("19 Timer row at current text size", app)
    }

    func testRadarUsesCivilDueDateWithoutTime() {
        continueAfterFailure = false
        let app = launchRadar(language: "en", dark: false)
        tap(app.buttons["task-details-\(report)"])
        toggle(app.descendants(matching: .any).matching(identifier: "task-time-toggle").firstMatch)
        tap(app.buttons["task-detail-save"].firstMatch)
        respondToPermissionPrompt()
        #if os(macOS)
        assertMacRadarShowsToday(in: app)
        #else
        let suffix = "· Due today"
        let callout = app.staticTexts.matching(
            NSPredicate(format: "label ENDSWITH %@ OR value ENDSWITH %@", suffix, suffix)
        ).firstMatch
        XCTAssertTrue(callout.waitForExistence(timeout: 5))
        #endif
        capture("18 All-day radar callout", app)
    }

    #if os(macOS)
    func testLocalReminderDelivery() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-reminders"])
        let expected = NSPredicate(
            format: "value CONTAINS %@ AND value CONTAINS %@",
            "Finalize DynamoDB single-table design", "Write offline tests for AI estimates"
        )
        let delivered = app.descendants(matching: .any).matching(identifier: "mac-ui-delivered-reminders")
        let marker = delivered.firstMatch
        XCTAssertTrue(marker.waitForExistence(timeout: 5))
        XCTAssertTrue(delivered.matching(expected).firstMatch.waitForExistence(timeout: 90),
                      "Delivered reminders: \(marker.value as? String ?? "")")
    }
    #else
    func testLocalNotificationActions() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false, arguments: ["--demo-reminders"])
        respondToPermissionPrompt()
        let notificationCenter = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let startTitle = "Finalize DynamoDB single-table design"
        let completionTitle = "Write offline tests for AI estimates"
        let first = app.buttons["task-timer-\(report)"]
        let second = app.buttons["task-complete-\(nextTask)"]
        show(first, in: app)

        revealNotification(startTitle, in: notificationCenter)
        let start = notificationCenter.buttons["Start Timer"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5), notificationCenter.debugDescription)
        attach("14 Start Timer notification action", screenshot: XCUIScreen.main.screenshot())
        activate(start)
        XCTAssertTrue(app.buttons["collapse-timer"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[startTitle].exists)
        capture("15 Timer opened from notification", app)
        collapseTimer(app.buttons["collapse-timer"], in: app)

        XCUIDevice.shared.press(.home)
        revealNotification(completionTitle, in: notificationCenter)
        let complete = notificationCenter.buttons["Mark Complete"].firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 5), notificationCenter.debugDescription)
        attach("16 Mark Complete notification action", screenshot: XCUIScreen.main.screenshot())
        activate(complete)
        XCTAssertNotEqual(app.state, .runningForeground)
        app.activate()
        XCTAssertTrue(second.waitForNonExistence(timeout: 5))
        capture("17 Task completed from notification", app)
    }

    private func revealNotification(_ title: String, in system: XCUIApplication) {
        let banner = system.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", title)
        ).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 75), system.windows.debugDescription)
        banner.press(forDuration: 1)
    }
    #endif

}

extension YishiTaskFirstUITests {
    private func runFlow(language: String, dark: Bool) throws {
        continueAfterFailure = false
        let app = launch(language: language, dark: dark, arguments: ["--demo-morning"])
        let first = app.buttons["task-timer-\(report)"]
        let second = app.buttons["task-timer-\(nextTask)"]
        let collapse = app.buttons["collapse-timer"]
        let mini = app.buttons["mini-timer-open"].firstMatch
        #if os(macOS)
        let returnControl = first
        let pause = app.buttons["task-timer-\(report)-toggle"]
        #else
        let returnControl = mini
        let pause = app.buttons["mini-timer-toggle"].firstMatch
        #endif
        let play = app.buttons["focus-control-play.fill"]
        let dial = app.sliders["focus-dial"].firstMatch

        show(first, in: app)
        let row = app.descendants(matching: .any)["task-row-\(report)"].firstMatch
        XCTAssertFalse(collapse.exists)
        #if os(iOS)
        XCTAssertEqual(app.tabBars.buttons.count, 4)
        #endif
        capture("01 Tasks", app)
        try assertTimerAccent(first, within: 0.4...1)
        try assertTimerAccent(second, within: 0.01...0.2)

        let preset = adjustUnstartedTimer(first, dial: dial, collapse: collapse, in: app)
        XCTAssertFalse(mini.exists)

        show(first, in: app)
        activate(first)
        XCTAssertTrue(dial.waitForExistence(timeout: 5))
        XCTAssertEqual(String(describing: dial.value), preset)
        tap(play)
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].exists)
        captureRunningTimerAndCollapse(collapse, in: app)
        capture("05 Running task after closing the timer", app)
        assertRunningTask(row, in: app, language: language)
        #if os(iOS)
        assertTabBarMinimizes(in: app, mini: mini, collapse: collapse)
        #endif
        tap(pause)
        tap(returnControl)
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        capture("06 Reopened paused timer", app)
        collapseTimer(collapse, in: app)
        XCTAssertEqual(pause.label, language == "en" ? "Resume" : "继续")

        show(second, in: app)
        activate(second)
        let confirm = matchingButton(app, "timer-switch-confirm", ["End Session and Switch", "结束当前计时并切换"])
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        capture("07 Switch confirmation", app)
        tap(matchingButton(app, "timer-switch-cancel", ["Cancel", "取消"]))
        XCTAssertTrue(returnControl.exists)
        activate(second)
        tap(confirm)
        tap(play)
        tap(app.buttons["focus-control-stop.fill"])
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5))
        XCTAssertFalse(mini.exists)
        capture("08 Stopped and highlighted", app)
        try assertTimerAccent(second, within: 0.01...0.2)

        show(second, in: app)
        activate(second)
        tap(play)
        completeAndUndo(in: app)
        show(second, in: app)
        #if os(macOS)
        capture("09 Restored task", app)
        #endif

        setReminder(in: app)
    }

    func assertRunningTask(_ row: XCUIElement, in app: XCUIApplication, language: String = "en") {
        let mini = app.buttons["mini-timer-open"].firstMatch
        let timer = row.buttons["task-timer-\(report)"]
        let toggle = row.buttons["task-timer-\(report)-toggle"]
        let details = row.buttons["task-details-\(report)"]
        let inProgress = language == "en" ? "In progress" : "进行中"
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        XCTAssertTrue(details.label.contains(inProgress), details.debugDescription)
        XCTAssertFalse(details.label.localizedCaseInsensitiveContains("Next #1"), details.debugDescription)
        #if os(macOS)
        XCTAssertFalse(mini.exists)
        XCTAssertNotNil((timer.value as? String)?.wholeMatch(of: /[0-9]{1,2}:[0-9]{2}/))
        XCTAssertEqual(toggle.label, language == "en" ? "Pause" : "暂停")
        #else
        XCTAssertTrue(mini.waitForExistence(timeout: 5))
        XCTAssertEqual(mini.label, language == "en" ? "Open timer" : "打开计时器")
        assertMiniTimerHasNoTaskTitle(mini, title: "Finalize DynamoDB single-table design")
        XCTAssertFalse(timer.exists)
        XCTAssertFalse(toggle.exists)
        #endif
    }

    func assertTimerAccent(_ button: XCUIElement, within expectedCoverage: ClosedRange<Double>) throws {
        let coverage = try timerAccentCoverage(of: button)
        XCTAssertTrue(
            expectedCoverage.contains(coverage),
            "\(button.identifier): accent covers \(coverage) of the button, expected \(expectedCoverage)"
        )
    }

    private func timerAccentCoverage(of button: XCUIElement) throws -> Double {
        let screenshot = button.screenshot().image
        #if os(macOS)
        let image = try XCTUnwrap(screenshot.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #else
        let image = try XCTUnwrap(screenshot.cgImage)
        #endif
        let width = image.width
        let height = image.height
        let bitmap = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = try XCTUnwrap(bitmap.data).assumingMemoryBound(to: UInt8.self)
        var accentCount = 0
        for pixel in 0..<(width * height) {
            let offset = pixel * 4
            let red = Int(pixels[offset])
            let green = Int(pixels[offset + 1])
            let blue = Int(pixels[offset + 2])
            if red - green > 35 && red - blue > 35 {
                accentCount += 1
            }
        }
        return Double(accentCount) / Double(width * height)
    }

    private func setReminder(in app: XCUIApplication) {
        let details = app.buttons["task-details-\(nextTask)"]
        show(details, in: app)
        activate(details)
        let hasDueDate = app.descendants(matching: .any).matching(identifier: "task-due-toggle").firstMatch
        app.revealTaskEditorControl(hasDueDate)
        // Removing the timed due date clears its time. A new due date starts as all-day.
        toggle(hasDueDate)
        let datePicker = app.descendants(matching: .any).matching(identifier: "task-due-date").firstMatch
        XCTAssertTrue(datePicker.waitForNonExistence(timeout: 3))
        app.revealTaskEditorControl(hasDueDate)
        toggle(hasDueDate)
        XCTAssertTrue(datePicker.waitForExistence(timeout: 3))
        let hasTime = app.descendants(matching: .any).matching(identifier: "task-time-toggle").firstMatch
        let timePicker = app.descendants(matching: .any).matching(identifier: "task-due-time").firstMatch
        XCTAssertTrue(timePicker.waitForNonExistence(timeout: 3), hasTime.debugDescription)
        capture("10 All-day details", app)
        app.revealTaskEditorControl(hasTime)
        toggle(hasTime)
        XCTAssertTrue(timePicker.waitForExistence(timeout: 3), hasTime.debugDescription)
        let picker = app.descendants(matching: .any).matching(identifier: "task-reminder-picker").firstMatch
        app.revealTaskEditorControl(picker)
        tap(picker)
        capture("11 Timed reminder choices", app)
        let names = ["5 Minutes Before", "提前 5 分钟"]
        #if os(macOS)
        let option = picker.menuItems.matching(NSPredicate(format: "title IN %@", names)).firstMatch
        #else
        let option = app.buttons.matching(NSPredicate(format: "label IN %@", names)).firstMatch
        #endif
        tap(option)
        capture("12 Timed task details", app)
        let save = app.buttons["task-detail-save"].firstMatch
        #if os(macOS)
        XCTAssertTrue(save.waitForExistence(timeout: 5) && save.isEnabled)
        save.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        #else
        show(save, in: app)
        activate(save)
        #endif
        respondToPermissionPrompt()
        show(details, in: app)
        capture("13 Task with reminder", app)
    }

    func launch(language: String, dark: Bool, arguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-task-first-today", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ] + arguments
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launchArguments.append("--demo-no-live-activity")
        app.launch()
        #endif
        return app
    }

    private func adjustUnstartedTimer(
        _ button: XCUIElement, dial: XCUIElement, collapse: XCUIElement, in app: XCUIApplication
    ) -> String {
        activate(button)
        XCTAssertTrue(dial.waitForExistence(timeout: 5))
        let preset = String(describing: dial.value)
        XCTAssertTrue(preset.contains("25"), preset)
        capture("02 Timer preset", app)
        #if os(iOS)
        let start = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.84, dy: 0.26))
        let end = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.84, dy: 0.76))
        start.press(forDuration: 0.05, thenDragTo: end)
        #else
        app.typeKey(.leftArrow, modifierFlags: [])
        #endif
        XCTAssertTrue(collapse.isHittable)
        XCTAssertNotEqual(String(describing: dial.value), preset)
        capture("03 Dial adjusted", app)
        collapseTimer(collapse, in: app, swipe: true)
        return preset
    }

    private func captureRunningTimerAndCollapse(_ button: XCUIElement, in app: XCUIApplication) {
        let time = app.descendants(matching: .any)["focus-time"].firstMatch
        XCTAssertTrue(time.exists)
        XCTAssertFalse((time.value as? String ?? "").hasPrefix("00:00"))
        capture("04 Running timer", app)
        #if os(iOS)
        XCTContext.runActivity(named: "Mid-swipe timer collapse") { _ in
            dragTimer(in: app, from: 0.48, to: 0.93, velocity: .default)
        }
        XCTAssertTrue(button.waitForNonExistence(timeout: 5))
        #else
        collapseTimer(button, in: app)
        #endif
    }

    func collapseTimer(_ button: XCUIElement, in app: XCUIApplication, swipe: Bool = false) {
        #if os(iOS)
        if swipe {
            dragTimer(in: app, from: 0.17, to: 0.52)
        } else {
            tap(button)
        }
        #else
        tap(button)
        #endif
        XCTAssertTrue(button.waitForNonExistence(timeout: 5))
    }

    func respondToPermissionPrompt() {
        #if os(iOS)
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 2) { allow.tap() }
        XCTAssertTrue(allow.waitForNonExistence(timeout: 5))
        #endif
    }

    private func matchingButton(_ app: XCUIApplication, _ identifier: String, _ labels: [String]) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ OR label IN %@", identifier, labels)).firstMatch
    }

    func show(_ element: XCUIElement, in app: XCUIApplication) {
        #if os(iOS)
        for _ in 0..<6 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        #endif
        XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing \(element)")
        XCTAssertTrue(element.isHittable, "Unable to reach \(element)")
    }

    private func showLeadingTimer(_ element: XCUIElement, in app: XCUIApplication) {
        #if os(iOS)
        let accessoryTop = app.frame.minY + app.frame.height * 0.75
        for _ in 0..<3 {
            if element.exists, element.frame.maxY < accessoryTop, element.isHittable { return }
            // Scroll the row clear of the tab bar and timer accessory before measuring the label.
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.87))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.60))
            start.press(forDuration: 0.15, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        #endif
        show(element, in: app)
    }

    func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 5), "Missing \(element)")
        activate(element)
    }

    private func toggle(_ element: XCUIElement) {
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 5), "Missing \(element)")
        #if os(iOS)
        let control = element.switches.firstMatch
        if control.exists {
            control.tap()
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5)).tap()
        }
        #else
        activate(element)
        #endif
    }

    func activate(_ element: XCUIElement) {
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    func capture(_ name: String, _ app: XCUIApplication) {
        #if os(macOS)
        let screenshot = app.mainTestWindow.screenshot()
        #else
        let screenshot = app.screenshot()
        #endif
        attach(name, screenshot: screenshot)
    }

    private func attach(_ name: String, screenshot: XCUIScreenshot) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
