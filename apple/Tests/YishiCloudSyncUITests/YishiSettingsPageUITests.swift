import XCTest

/// Every control on the one Settings page, and that the page has no second level.
@MainActor
final class YishiSettingsPageUITests: XCTestCase {
    func testEveryControlWorksOnTheOnePageInEnglish() { useEveryControl(.english, dark: false) }
    func testEveryControlWorksOnTheOnePageInChinese() { useEveryControl(.chinese, dark: true) }

    private func useEveryControl(_ words: Words, dark: Bool) {
        continueAfterFailure = false
        let app = launch(words, dark: dark)
        openSettings(words, in: app)
        assertOneLevel(words, in: app)
        capture("\(words.language) defaults", in: app)

        setLengths(words, in: app)
        chooseKeepCounting(words, in: app)
        capture("\(words.language) keep counting", in: app)
        flipAlerts(in: app)
        XCTAssertTrue(app.staticTexts[words.usedInReplay].exists, app.debugDescription)
        wakeAtBedtime(words, in: app)
        XCTAssertTrue(app.staticTexts[words.noSleep].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.staticTexts[words.usedInReplay].exists)
        capture("\(words.language) same time", in: app)

        openTasks(words, in: app)
        openSettings(words, in: app)
        assertLengths(focus: 26, rest: 6, words, in: app)
        assertValue("0", of: app.switches["timer-alerts-toggle"].firstMatch)
        assertKeepCounting(words, in: app)
        XCTAssertTrue(app.staticTexts[words.noSleep].waitForExistence(timeout: 5))
    }

    private func assertOneLevel(_ words: Words, in app: XCUIApplication) {
        XCTAssertFalse(app.descendants(matching: .any)["focus-settings-link"].exists)
        for id in [
            "focus-length", "break-length", "focus-end-behavior", "timer-alerts-toggle", "sleep-bedtime", "sleep-wake-time",
        ] {
            XCTAssertTrue(app.descendants(matching: .any)[id].firstMatch.waitForExistence(timeout: 5), id)
        }
        #if os(macOS)
        // The pictures repeat the rows, so VoiceOver must not meet their hour ticks. On iOS, XCTest also lists hidden elements.
        let ticks = app.staticTexts.matching(NSPredicate(format: "value MATCHES %@ OR label MATCHES %@", words.tick, words.tick))
        XCTAssertEqual(ticks.count, 0, app.debugDescription)
        #endif
        assertLengths(focus: 25, rest: 5, words, in: app)
    }

    // MARK: - Controls

    #if os(macOS)
    private func setLengths(_ words: Words, in app: XCUIApplication) {
        // One length is typed and one is stepped.
        let field = app.textFields["focus-length-field"]
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeText("26\n")
        app.steppers["break-length"].firstMatch.incrementArrows.firstMatch.click()
        assertLengths(focus: 26, rest: 6, words, in: app)
    }

    private func assertLengths(focus: Int, rest: Int, _ words: Words, in app: XCUIApplication) {
        XCTAssertTrue(wait { app.textFields["focus-length-field"].value as? String == "\(focus)" }, app.debugDescription)
        XCTAssertTrue(wait { app.textFields["break-length-field"].value as? String == "\(rest)" }, app.debugDescription)
    }

    private func chooseKeepCounting(_ words: Words, in app: XCUIApplication) {
        assertValue("1", of: radioButton(words.startBreak, in: app))
        radioButton(words.keepCounting, in: app).click()
        assertKeepCounting(words, in: app)
    }

    private func radioButton(_ name: String, in app: XCUIApplication) -> XCUIElement {
        // macOS puts the name of the group before the name of the button.
        app.radioButtons.matching(NSPredicate(format: "label ENDSWITH %@", name)).firstMatch
    }

    private func assertKeepCounting(_ words: Words, in app: XCUIApplication) {
        assertValue("1", of: radioButton(words.keepCounting, in: app))
        assertValue("0", of: radioButton(words.startBreak, in: app))
    }

    private func flipAlerts(in app: XCUIApplication) {
        let toggle = app.switches["timer-alerts-toggle"].firstMatch
        assertValue("1", of: toggle)
        toggle.click()
        assertValue("0", of: toggle)
    }

    private func wakeAtBedtime(_ words: Words, in app: XCUIApplication) {
        // Bedtime moves to the default wake time, 7 in the morning.
        let bedtime = app.descendants(matching: .any)["sleep-bedtime"].firstMatch
        bedtime.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).click()
        app.typeText(words.isEnglish ? "7\t00\ta" : "07\t00")
    }

    private func openSettings(_ words: Words, in app: XCUIApplication) {
        choose("sidebar-settings", in: app)
        XCTAssertTrue(app.textFields["focus-length-field"].waitForExistence(timeout: 6), app.debugDescription)
    }

    private func openTasks(_ words: Words, in app: XCUIApplication) { choose("sidebar-tasks", in: app) }

    private func choose(_ row: String, in app: XCUIApplication) {
        let element = app.descendants(matching: .any)[row].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 5), app.debugDescription)
        element.click()
    }

    func testTheNarrowestWindowShowsEveryRow() {
        continueAfterFailure = false
        for words in [Words.english, .chinese] {
            let app = launch(words, dark: false)
            openSettings(words, in: app)
            let window = app.mainTestWindow
            let handle = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.55)).withOffset(CGVector(dx: -1, dy: 0))
            handle.click(forDuration: 0.1, thenDragTo: handle.withOffset(CGVector(dx: -600, dy: 0)))
            let ids = [
                "focus-length-field", "focus-length", "break-length", "timer-alerts-toggle", "sleep-bedtime", "sleep-wake-time",
            ]
            for id in ids {
                let control = app.descendants(matching: .any)[id].firstMatch
                XCTAssertTrue(control.exists, id)
                XCTAssertGreaterThanOrEqual(control.frame.minX, window.frame.minX, id)
                XCTAssertLessThanOrEqual(control.frame.maxX, window.frame.maxX, id)
            }
            capture("\(words.language) narrow window", in: app)
            app.terminate()
        }
    }
    #else
    private func setLengths(_ words: Words, in app: XCUIApplication) {
        for id in ["focus-length", "break-length"] {
            let stepper = app.steppers[id]
            stepper.buttons["\(id)-Increment"].tap()
            stepper.buttons["\(id)-Increment"].tap()
            stepper.buttons["\(id)-Decrement"].tap()
        }
        assertLengths(focus: 26, rest: 6, words, in: app)
    }

    private func assertLengths(focus: Int, rest: Int, _ words: Words, in app: XCUIApplication) {
        for (id, minutes) in [("focus-length", focus), ("break-length", rest)] {
            let spoken = words.isEnglish ? "\(minutes) minutes" : "\(minutes) 分钟"
            assertValue(spoken, of: app.steppers[id])
        }
    }

    private func chooseKeepCounting(_ words: Words, in app: XCUIApplication) {
        let menu = app.buttons["focus-end-behavior"].firstMatch
        menu.tap()
        let option = app.buttons[words.keepCounting].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons[words.startBreak].firstMatch.exists)
        option.tap()
        assertKeepCounting(words, in: app)
    }

    private func assertKeepCounting(_ words: Words, in app: XCUIApplication) {
        let menu = app.buttons["focus-end-behavior"].firstMatch
        XCTAssertTrue(wait { "\(menu.label) \(menu.value ?? "")".contains(words.keepCounting) }, menu.debugDescription)
    }

    private func flipAlerts(in app: XCUIApplication) {
        let toggle = app.switches["timer-alerts-toggle"].firstMatch
        assertValue("1", of: toggle)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
        assertValue("0", of: toggle)
    }

    private func wakeAtBedtime(_ words: Words, in app: XCUIApplication) {
        app.swipeUp()
        // Bedtime moves to the default wake time, 7 in the morning.
        app.descendants(matching: .any)["sleep-bedtime"].firstMatch.tap()
        let wheels = app.pickerWheels
        XCTAssertTrue(wheels.firstMatch.waitForExistence(timeout: 4), app.debugDescription)
        wheels.element(boundBy: 0).adjust(toPickerWheelValue: words.isEnglish ? "7" : "07")
        if wheels.count > 2 { wheels.element(boundBy: 2).adjust(toPickerWheelValue: "am") }
        // A tap beside the wheels closes them.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(wheels.firstMatch.waitForNonExistence(timeout: 5))
    }

    private func openSettings(_ words: Words, in app: XCUIApplication) {
        app.tabBars.buttons[words.settings].firstMatch.tap()
        XCTAssertTrue(app.steppers["focus-length"].waitForExistence(timeout: 6), app.debugDescription)
    }

    private func openTasks(_ words: Words, in app: XCUIApplication) {
        app.tabBars.buttons[words.tasks].firstMatch.tap()
        XCTAssertTrue(app.steppers["focus-length"].waitForNonExistence(timeout: 5))
    }

    func testTheLargestTextReachesEveryControl() {
        continueAfterFailure = false
        for words in [Words.english, .chinese] {
            let app = launch(words, dark: false, arguments: [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ])
            openSettings(words, in: app)
            capture("\(words.language) largest text 1", in: app)
            var page = 1
            for id in ["focus-length-Increment", "break-length-Increment", "focus-end-behavior", "timer-alerts-toggle",
                       "sleep-bedtime", "sleep-wake-time"] {
                let control = app.descendants(matching: .any)[id].firstMatch
                for _ in 0..<8 where !(control.exists && control.isHittable) {
                    app.swipeUp(velocity: .slow)
                    page += 1
                    capture("\(words.language) largest text \(page)", in: app)
                }
                XCTAssertTrue(control.isHittable, id)
                XCTAssertGreaterThanOrEqual(control.frame.minX, 0, id)
                XCTAssertLessThanOrEqual(control.frame.maxX, app.windows.firstMatch.frame.maxX, id)
            }
            app.terminate()
        }
    }
    #endif

    // MARK: - Helpers

    private func launch(_ words: Words, dark: Bool, arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--demo-settings", "--demo-task-first-today", "--demo-no-live-activity", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(words.language))", "-AppleLocale", words.isEnglish ? "en_AU" : "zh_CN",
        ] + arguments
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
    }

    private func assertValue(_ value: String, of element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.debugDescription)
        XCTAssertTrue(wait { String(describing: element.value ?? "") == value }, element.debugDescription)
    }

    private func wait(for condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter.wait(for: [expectation], timeout: 5) == .completed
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

    private struct Words {
        let language: String
        let settings: String
        let tasks: String
        let startBreak: String
        let keepCounting: String
        let usedInReplay: String
        let noSleep: String
        /// The hour ticks under the day picture.
        let tick: String
        var isEnglish: Bool { language == "en" }

        static let english = Words(
            language: "en", settings: "Settings", tasks: "Tasks", startBreak: "Start Break", keepCounting: "Keep Counting",
            usedInReplay: "Used in Replay Day.", noSleep: "Replay Day leaves sleep out.", tick: "(12|6).[ap]m"
        )
        static let chinese = Words(
            language: "zh-Hans", settings: "设置", tasks: "任务", startBreak: "自动休息", keepCounting: "继续计时",
            usedInReplay: "用于「回放这一天」。", noSleep: "「回放这一天」不画睡眠。", tick: "12|18|0|6"
        )
    }
}
