import XCTest

#if DEBUG
/// The way from the list to a running timer, and from there to another item.
@MainActor
final class YishiMainFlowUITests: XCTestCase {
    private let report = "11111111-1111-1111-1111-111111111111"
    private let other = "22222222-2222-2222-2222-222222222222"
    private let longTitle = "Prepare the quarterly planning review with the notes from every team, the open questions and a "
        + "short list of decisions that need an answer this week"
    private let longChineseTitle = "准备季度规划评审：整理各个小组的会议记录、还没有答案的问题，以及这一周需要做出决定的事项清单，"
        + "并把结论发给所有参加的人"

    #if os(iOS)
    func testRadarLineAndSwitchEnglishLight() {
        let app = launch(language: "en", dark: false)
        let line = app.buttons["planning-radar-line"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 8))
        XCTAssertNotNil(line.label.wholeMatch(of: /Radar: Urgent: [0-9]+, On track: [0-9]+/), line.label)
        capture("en light 01 radar line", app)
        line.tap()
        let collapse = app.buttons["planning-radar-collapse"].firstMatch
        XCTAssertTrue(collapse.waitForExistence(timeout: 3))
        capture("en light 02 radar open", app)
        app.terminate()
        app.launch()
        XCTAssertTrue(collapse.waitForExistence(timeout: 8), "The device must remember the open radar.")
        collapse.tap()
        XCTAssertTrue(line.waitForExistence(timeout: 3))
        checkSwitch(in: app, prefix: "en light", language: "en")
    }

    func testPagesChineseDark() {
        let app = launch(language: "zh-Hans", dark: true)
        let line = app.buttons["planning-radar-line"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 8))
        XCTAssertNotNil(line.label.wholeMatch(of: /雷达：紧急 [0-9]+ 项，从容 [0-9]+ 项/), line.label)
        capture("zh dark 01 radar line", app)
        checkSwitch(in: app, prefix: "zh dark", language: "zh-Hans")
    }
    #else
    func testKeyboardEnglishLight() {
        let app = launch(language: "en", dark: false)
        let list = app.mainTestWindow.scrollViews["task-planning-scroll"].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 8))
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(list.waitForNonExistence(timeout: 3))
        capture("en light 01 command 3", app)
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(app.buttons["schedule-breakdown-open"].firstMatch.waitForExistence(timeout: 3))
        app.typeKey("n", modifierFlags: .command)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        title.typeText("Two words")
        app.typeKey("3", modifierFlags: .command)
        XCTAssertEqual(title.value as? String, "Two words", "A page shortcut must not close the sheet.")
        capture("en light 02 new task", app)
        app.buttons["task-detail-cancel"].firstMatch.click()
        let discard = app.buttons["task-draft-discard"].firstMatch
        if discard.waitForExistence(timeout: 1) { discard.click() }
        XCTAssertTrue(list.waitForExistence(timeout: 3))
        checkSwitch(in: app, prefix: "en light", language: "en")
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(list.waitForExistence(timeout: 3))
    }

    func testPagesChineseDark() {
        let app = launch(language: "zh-Hans", dark: true)
        capture("zh dark 01 tasks", app)
        checkSwitch(in: app, prefix: "zh dark", language: "zh-Hans")
    }
    #endif

    private func checkSwitch(in app: XCUIApplication, prefix: String, language: String) {
        let play = app.buttons["focus-control-play.fill"].firstMatch
        let pause = app.buttons["focus-control-pause.fill"].firstMatch
        activate(app.buttons["task-timer-\(report)"].firstMatch)
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        capture("\(prefix) 03 long title", app)
        #if os(macOS)
        app.typeKey(.space, modifierFlags: [])
        XCTAssertTrue(pause.waitForExistence(timeout: 3), "Space must start the timer.")
        app.typeKey(.space, modifierFlags: [])
        XCTAssertTrue(pause.waitForNonExistence(timeout: 3), "Space must pause the timer.")
        app.typeKey(.space, modifierFlags: [])
        #else
        play.tap()
        #endif
        XCTAssertTrue(pause.waitForExistence(timeout: 3))
        activate(app.buttons["collapse-timer"].firstMatch)

        let next = app.buttons["task-timer-\(other)"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        activate(next)
        let labels = language == "en" ? ["End and Start"] : ["结束并开始"]
        let confirm = app.buttons.matching(
            NSPredicate(format: "identifier == 'timer-switch-confirm' OR label IN %@", labels)
        ).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        let message = language == "en"
            ? "This session is under a minute. It will be recorded too." : "现在这次不到 1 分钟，也会记下来。"
        XCTAssertTrue(app.staticTexts[message].firstMatch.exists, app.debugDescription)
        capture("\(prefix) 04 switch question", app)
        activate(confirm)
        XCTAssertTrue(pause.waitForExistence(timeout: 5), "The other timer must run at once.")
        capture("\(prefix) 05 switched", app)
    }

    private func launch(language: String, dark: Bool) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-task-first-today", "--demo-morning", dark ? "--demo-dark" : "--demo-light",
            "--demo-task-title=\(language == "en" ? longTitle : longChineseTitle)",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ]
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launchArguments.append("--demo-no-live-activity")
        app.launch()
        #endif
        return app
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing \(element)")
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        #if os(macOS)
        let screenshot = app.mainTestWindow.screenshot()
        #else
        let screenshot = app.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
