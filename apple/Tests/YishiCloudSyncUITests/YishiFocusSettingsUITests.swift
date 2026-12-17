import XCTest

@MainActor
final class YishiFocusSettingsUITests: XCTestCase {
    private static let seededTimerID = "task-timer-11111111-1111-1111-1111-111111111111"

    func testEnglishLight() { captureSettings(language: "en", dark: false) }
    func testEnglishDark() { captureSettings(language: "en", dark: true) }
    func testChineseLight() { captureSettings(language: "zh-Hans", dark: false) }
    func testChineseDark() { captureSettings(language: "zh-Hans", dark: true) }

    func testStoppedEffortEnglishLight() { captureStoppedEffort(language: "en", dark: false) }
    func testStoppedEffortEnglishDark() { captureStoppedEffort(language: "en", dark: true) }
    func testStoppedEffortChineseLight() { captureStoppedEffort(language: "zh-Hans", dark: false) }
    func testStoppedEffortChineseDark() { captureStoppedEffort(language: "zh-Hans", dark: true) }

    func testAutomaticBreakAndKeepCounting() {
        continueAfterFailure = false
        #if os(macOS)
        let app = launch(language: "en", dark: false, short: true)
        // Allow time for Mac XCTest to quiesce after starting the next accelerated focus block.
        let focusMinutes = 3
        let focusTimeout: TimeInterval = 30
        openTasks(in: app)
        #else
        let app = launch(language: "en", dark: false, short: true)
        let focusMinutes = 1
        let focusTimeout: TimeInterval = 13
        #endif
        openSettings(in: app, language: "en")
        #if os(macOS)
        enter(focusMinutes, in: app.textFields["focus-length-field"])
        enter(1, in: app.textFields["break-length-field"])
        #else
        activate(app.steppers["focus-length"].buttons["focus-length-Decrement"])
        activate(app.steppers["break-length"].buttons["break-length-Decrement"])
        #endif
        openTasks(in: app)
        openTaskTimer(in: app, expectedMinutes: focusMinutes)
        let play = app.buttons["focus-control-play.fill"]
        activate(play)
        let skip = app.buttons["focus-control-forward.end"]
        let breakOver = app.descendants(matching: .any)["focus-break-over"].firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: focusTimeout), app.debugDescription)
        capture("Timer automatic break", in: app)
        XCTAssertTrue(breakOver.waitForExistence(timeout: 10))
        capture("Timer break over", in: app)
        activate(play)
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].waitForExistence(timeout: 4))
        let stop = app.buttons["focus-control-stop.fill"]
        activate(stop)
        XCTAssertTrue(stop.waitForNonExistence(timeout: 5), app.debugDescription)

        openSettings(in: app, language: "en")
        #if os(iOS)
        activate(app.buttons["focus-end-behavior"].firstMatch)
        #endif
        activate(app.descendants(matching: .any).matching(NSPredicate(
            format: "label ENDSWITH %@", "Keep counting (flow overtime)"
        )).firstMatch)
        openTasks(in: app)
        openTaskTimer(in: app, expectedMinutes: focusMinutes)
        activate(play)
        let manualBreak = app.buttons["focus-control-cup.and.saucer"]
        XCTAssertTrue(manualBreak.waitForExistence(timeout: focusTimeout))
        XCTAssertFalse(skip.exists)
        capture("Timer flow overtime", in: app)
        activate(manualBreak)
        XCTAssertTrue(skip.waitForExistence(timeout: 4))
        activate(skip)
        XCTAssertTrue(breakOver.waitForExistence(timeout: 4))
    }

    #if os(macOS)
    func testSettingsStaysPinnedWithLargeSidebarRows() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false, arguments: ["-NSTableViewDefaultSizeMode", "3"])
        openTasks(in: app)
        let tasks = app.outlineRows.containing(.any, identifier: "sidebar-tasks").firstMatch
        let settings = app.outlineRows.containing(.any, identifier: "sidebar-settings").firstMatch
        XCTAssertGreaterThan(tasks.frame.height, 32)
        assertSettingsRowVisible(settings, in: app.mainTestWindow)
        capture("Large sidebar rows", in: app)
        activate(settings.descendants(matching: .any)["sidebar-settings"].firstMatch)
        XCTAssertTrue(app.descendants(matching: .any)["focus-settings-link"].firstMatch.waitForExistence(timeout: 5))
    }

    private func assertSettingsRowVisible(_ settings: XCUIElement, in window: XCUIElement) {
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        let pinned = NSPredicate { _, _ in
            let gap = window.frame.maxY - settings.frame.maxY
            return (0...34).contains(gap) && settings.descendants(matching: .any)["sidebar-settings"].firstMatch.isHittable
        }
        let expectation = XCTNSPredicateExpectation(predicate: pinned, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed, settings.debugDescription)
    }

    func testCommandCommaKeepsTasksReachableFromFocusSettings() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        openTasks(in: app)
        openSettings(in: app, language: "en", withShortcut: true)
        enter(4, in: app.textFields["focus-length-field"])
        enter(2, in: app.textFields["break-length-field"])
        let tasks = app.descendants(matching: .any)["sidebar-tasks"].firstMatch
        XCTAssertTrue(tasks.waitForExistence(timeout: 3), app.debugDescription)
        activate(tasks)
        XCTAssertTrue(app.buttons[Self.seededTimerID].waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["focus-length-field"].exists)
        assertSidebarSelection("sidebar-tasks", in: app)
    }
    #endif

    #if os(iOS)
    func testBreakOverNotificationOpensTheSameTimer() {
        continueAfterFailure = false
        let app = launchWithNotifications()
        allowFixtureNotifications()
        openTaskTimer(in: app, expectedMinutes: 2)
        activate(app.buttons["focus-control-play.fill"])

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        let breakOver = springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "Break over")
        ).firstMatch
        XCTAssertTrue(breakOver.waitForExistence(timeout: 35), springboard.debugDescription)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Break over background notification"
        attachment.lifetime = .keepAlways
        add(attachment)
        breakOver.tap()
        XCTAssertTrue(app.descendants(matching: .any)["focus-break-over"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Finalize DynamoDB single-table design"].exists)
    }

    private func launchWithNotifications() -> XCUIApplication {
        launch(
            language: "en", dark: false, short: true,
            arguments: ["--demo-settings-notifications", "--demo-recurring"]
        )
    }

    private func allowFixtureNotifications() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 8) {
            allow.tap()
            XCTAssertTrue(allow.waitForNonExistence(timeout: 5))
        }
    }

    func testLiveActivityUpdatesOnTheLockScreen() {
        verifyLiveActivity(
            language: "en", dark: false,
            title: "Finalize DynamoDB single-table design and document the rollout and verification plan",
            phases: ["Focusing", "Flow overrun", "Break", "Break over"]
        )
    }

    func testChineseLiveActivityWithLongTitle() throws {
        try XCTSkipUnless(
            Locale.preferredLanguages.first?.hasPrefix("zh-Hans") == true,
            "Select Simplified Chinese as the simulator language for the Live Activity extension."
        )
        verifyLiveActivity(
            language: "zh-Hans", dark: true,
            title: "完成 DynamoDB 单表建模设计并验证所有查询与索引的迁移方案",
            phases: ["专注", "心流超时", "休息", "休息结束"]
        )
    }

    func testLiveActivityShowsAutomaticBreakWhileBackgrounded() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false, short: true, arguments: ["--demo-live-activity", "--demo-tab=focus"])
        activate(app.buttons["focus-control-play.fill"])
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        showLockScreen(in: springboard)
        for phase in ["Focusing", "Break", "Break over"] {
            let card = activityCard(
                "focus-activity-lock-screen", phase: phase, title: "Finalize DynamoDB single-table design", in: springboard
            )
            XCTAssertTrue(card.waitForExistence(timeout: 70), springboard.debugDescription)
            allowLiveActivities(in: springboard)
            captureScreen("en Lock Screen automatic \(phase)")
        }
        finishLiveActivity(in: app, springboard: springboard)
    }

    private func verifyLiveActivity(language: String, dark: Bool, title: String, phases: [String]) {
        continueAfterFailure = false
        let app = launch(
            language: language, dark: dark, short: true,
            arguments: ["--demo-live-activity", "--demo-keep-counting", "--demo-tab=focus", "--demo-task-title=\(title)"]
        )
        assertTimer(title: title, in: app)
        activate(app.buttons["focus-control-play.fill"])

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for (index, phase) in phases.enumerated() {
            if index == 2 {
                activate(app.buttons["focus-control-cup.and.saucer"])
            }
            activate(app.buttons["collapse-timer"])
            XCUIDevice.shared.press(.home)
            showLockScreen(in: springboard)
            let lockCard = activityCard("focus-activity-lock-screen", phase: phase, title: title, in: springboard)
            XCTAssertTrue(lockCard.waitForExistence(timeout: 70), springboard.debugDescription)
            allowLiveActivities(in: springboard)
            captureScreen("\(language) Lock Screen \(phase)")
            lockCard.tap()
            assertTimer(title: title, in: app)

            activate(app.buttons["collapse-timer"])
            XCUIDevice.shared.press(.home)
            let island = springboard.descendants(matching: .any).matching(NSPredicate(
                format: "identifier BEGINSWITH %@ AND identifier CONTAINS %@",
                "jindo-container-view:", "client-identifier:com.apple.chrono.WidgetRenderer-Activities"
            )).firstMatch
            XCTAssertTrue(island.waitForExistence(timeout: 12), springboard.debugDescription)
            captureScreen("\(language) Compact Island \(phase)")
            if index == 0 {
                island.tap()
                assertTimer(title: title, in: app)
                activate(app.buttons["collapse-timer"])
                XCUIDevice.shared.press(.home)
                XCTAssertTrue(island.waitForExistence(timeout: 6), springboard.debugDescription)
            }
            island.press(forDuration: 0.8)
            let expanded = activityCard("focus-activity-expanded", phase: phase, title: title, in: springboard)
            XCTAssertTrue(expanded.waitForExistence(timeout: 6), springboard.debugDescription)
            captureScreen("\(language) Expanded Island \(phase)")
            expanded.tap()
            assertTimer(title: title, in: app)
        }
        finishLiveActivity(in: app, springboard: springboard)
    }

    private func finishLiveActivity(in app: XCUIApplication, springboard: XCUIApplication) {
        app.activate()
        activate(app.buttons["focus-control-play.fill"])
        activate(app.buttons["focus-control-stop.fill"])
        XCUIDevice.shared.press(.home)
        showLockScreen(in: springboard)
        let card = springboard.descendants(matching: .any)["focus-activity-lock-screen"].firstMatch
        XCTAssertTrue(card.waitForNonExistence(timeout: 8))
        app.activate()
    }

    private func showLockScreen(in springboard: XCUIApplication) {
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.17, dy: 0.003))
        let bottom = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.17, dy: 0.74))
        top.press(forDuration: 0.05, thenDragTo: bottom)
    }

    private func allowLiveActivities(in springboard: XCUIApplication) {
        let labels = ["Allow", "Always Allow", "允许", "始终允许"]
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN %@", labels)).firstMatch
        if allow.waitForExistence(timeout: 2) {
            allow.tap()
            XCTAssertTrue(allow.waitForNonExistence(timeout: 5))
        }
    }

    private func activityCard(
        _ identifier: String, phase: String, title: String, in springboard: XCUIApplication
    ) -> XCUIElement {
        springboard.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS[c] %@ AND label CONTAINS %@",
            identifier, phase, title
        )).firstMatch
    }

    private func assertTimer(title: String, in app: XCUIApplication) {
        XCTAssertTrue(app.buttons["collapse-timer"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts[title].exists)
    }

    private func captureScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    #endif

    private func launch(language: String, dark: Bool, short: Bool = false, arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--demo-settings", "--demo-task-first-today", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ] + (short ? ["--demo-settings-short"] : []) + arguments
        #if os(macOS)
        app.launchMacUITest()
        #else
        if !arguments.contains("--demo-live-activity") {
            app.launchArguments.append("--demo-no-live-activity")
        }
        app.launch()
        let showsTimer = arguments.contains("--demo-tab=focus") || arguments.contains("--demo-stopped-effort")
        let readyID = showsTimer ? "collapse-timer" : Self.seededTimerID
        XCTAssertTrue(app.buttons[readyID].waitForExistence(timeout: 8), app.debugDescription)
        #endif
        return app
    }

    private func captureSettings(language: String, dark: Bool) {
        continueAfterFailure = false
        let app = launch(language: language, dark: dark)
        let locale = "\(language)-\(dark ? "dark" : "light")"
        #if os(macOS)
        openTasks(in: app)
        assertSidebarSelection("sidebar-tasks", in: app)
        capture("\(locale) settings unselected", in: app)
        #endif
        openSettings(in: app, language: language, rootCapture: "\(locale) settings root")
        verifyTimerAlertSwitch(language: language, appearance: locale, in: app)
    }

    private func openSettings(
        in app: XCUIApplication, language: String, withShortcut: Bool = false, rootCapture: String? = nil
    ) {
        let title = language == "en" ? "Settings" : "设置"
        let link = app.descendants(matching: .any)["focus-settings-link"].firstMatch
        #if os(macOS)
        if withShortcut {
            app.typeKey(",", modifierFlags: .command)
        } else {
            activate(sidebarRow("sidebar-settings", in: app))
        }
        #else
        activate(app.tabBars.buttons[title].firstMatch)
        #endif
        if !link.exists {
            #if os(iOS)
            let back = app.navigationBars.buttons[title].firstMatch
            if back.exists { activate(back) }
            #endif
        }
        XCTAssertTrue(link.waitForExistence(timeout: 6), app.debugDescription)
        if let rootCapture {
            #if os(macOS)
            assertSidebarSelection("sidebar-settings", in: app)
            #endif
            capture(rootCapture, in: app)
        }
        activate(link)
        #if os(macOS)
        XCTAssertTrue(app.textFields["focus-length-field"].waitForExistence(timeout: 5))
        #else
        XCTAssertTrue(app.steppers["focus-length"].waitForExistence(timeout: 5))
        #endif
    }

    private func openTasks(in app: XCUIApplication) {
        #if os(macOS)
        activate(sidebarRow("sidebar-tasks", in: app))
        #else
        activate(app.tabBars.buttons["Tasks"].firstMatch)
        #endif
    }

    private func openTaskTimer(in app: XCUIApplication, expectedMinutes: Int) {
        activate(app.buttons[Self.seededTimerID])
        let dial = app.descendants(matching: .any)["focus-dial"].firstMatch
        XCTAssertTrue(dial.waitForExistence(timeout: 5))
        #if os(macOS)
        XCTAssertEqual((dial.value as? NSNumber)?.intValue, expectedMinutes, dial.debugDescription)
        #else
        XCTAssertTrue((dial.value as? String)?.contains("\(expectedMinutes) minute") == true, dial.debugDescription)
        #endif
    }

    #if os(macOS)
    private func assertSidebarSelection(_ identifier: String, in app: XCUIApplication) {
        let selected = app.outlineRows.allElementsBoundByIndex.filter(\.isSelected)
        XCTAssertEqual(selected.count, 1, app.debugDescription)
        XCTAssertTrue(selected.first?.descendants(matching: .any)[identifier].exists == true)
    }

    private func sidebarRow(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let row = app.descendants(matching: .any)[identifier].firstMatch
        if !row.exists {
            let back = app.toolbars.buttons["chevron.backward"].firstMatch
            if back.exists { activate(back) }
            let toggle = app.sidebarToolbarButton
            if !row.exists, toggle.exists { activate(toggle) }
        }
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        return row
    }

    private func enter(_ value: Int, in field: XCUIElement) {
        activate(field)
        field.typeKey("a", modifierFlags: .command)
        field.typeText("\(value)\n")
    }
    #endif

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.debugDescription)
        #if os(macOS)
        XCUIApplication().activate()
        element.click()
        #else
        element.tap()
        #endif
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        #if os(macOS)
        let window = app.mainTestWindow
        #else
        let window = app.windows.firstMatch
        #endif
        let attachment = XCTAttachment(screenshot: window.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

@MainActor
private extension YishiFocusSettingsUITests {
    func verifyTimerAlertSwitch(language: String, appearance: String, in app: XCUIApplication) {
        let toggle = app.switches["timer-alerts-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), app.debugDescription)
        let title = language == "en" ? "Time's Up Alerts" : "到点提醒"
        #if os(macOS)
        XCTAssertTrue(app.staticTexts[title].exists, app.debugDescription)
        XCTAssertFalse(app.descendants(matching: .any)["mindful-break-toggle"].exists)
        let footer = language == "en" ? "Shows a notification when a focus block or break ends." : "专注到点和休息结束时发通知。"
        #else
        XCTAssertEqual(toggle.label, title)
        let footer = language == "en"
            ? "Alerts when a focus block or break ends. Vibrates only when iPhone is in Silent Mode."
            : "专注到点和休息结束时提醒。iPhone 静音时只震动。"
        #endif
        XCTAssertTrue(app.staticTexts[footer].exists, app.debugDescription)
        assertSwitch("1", on: toggle)
        capture("\(appearance) focus settings", in: app)
        flipSwitch(toggle)
        assertSwitch("0", on: toggle)
        flipSwitch(toggle)
        assertSwitch("1", on: toggle)
    }

    private func assertSwitch(_ value: String, on toggle: XCUIElement) {
        let predicate = NSPredicate { _, _ in String(describing: toggle.value ?? "") == value }
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed, toggle.debugDescription)
    }

    private func flipSwitch(_ toggle: XCUIElement) {
        #if os(macOS)
        activate(toggle)
        #else
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
        #endif
    }

}

private extension YishiFocusSettingsUITests {
    func captureStoppedEffort(language: String, dark: Bool) {
        continueAfterFailure = false
        let app = launch(language: language, dark: dark, arguments: ["--demo-stopped-effort"])
        activate(app.buttons["focus-control-stop.fill"])
        let row = app.buttons["task-details-11111111-1111-1111-1111-111111111111"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8), app.debugDescription)
        let expected = language == "en"
            ? "1 completed block, 10 partial minutes, 1 remaining block"
            : "已完成 1 个专注时段，提前停止累计 10 分钟，还剩 1 个专注时段"
        XCTAssertEqual(row.value as? String, expected, row.debugDescription)
        capture("Stopped effort \(language) \(dark ? "dark" : "light")", in: app)
        #if os(macOS)
        activate(row)
        let effort = app.descendants(matching: .any)["task-effort-summary"].firstMatch
        XCTAssertTrue(effort.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(effort.value as? String, expected, effort.debugDescription)
        capture("Stopped effort inspector \(language) \(dark ? "dark" : "light")", in: app)
        #endif
    }
}
