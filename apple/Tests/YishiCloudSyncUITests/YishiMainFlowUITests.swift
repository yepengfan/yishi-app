import XCTest

#if DEBUG
/// The way from the list to a running timer, and from there to another item.
@MainActor
final class YishiMainFlowUITests: YishiStepTestCase {
    private let report = "11111111-1111-1111-1111-111111111111"
    private let other = "22222222-2222-2222-2222-222222222222"
    private let longTitle = "Prepare the quarterly planning review with the notes from every team, the open questions and a "
        + "short list of decisions that need an answer this week"
    private let longChineseTitle = "准备季度规划评审：整理各个小组的会议记录、还没有答案的问题，以及这一周需要做出决定的事项清单，"
        + "并把结论发给所有参加的人"

    #if os(iOS)
    func testTheWayToARunningTimerEnglishLight() {
        var app: XCUIApplication?
        let start = { self.launch(language: "en", dark: false) }
        step("Radar", in: &app, start: start) { checkRadar(in: $0) }
        step("Switch", in: &app, start: start) { checkSwitch(in: $0, prefix: "en light", language: "en") }
        step("Quick add", in: &app, start: start) { checkQuickAdd(in: $0, prefix: "en light", language: "en") }
    }

    /// The row of words opens and closes the radar at one place, and a drag on the card does the same.
    private func checkRadar(in app: XCUIApplication) {
        let radar = app.buttons["planning-radar-switch"].firstMatch
        let isOpen = { radar.value as? String == "Expanded" }
        XCTAssertTrue(radar.waitForExistence(timeout: 8))
        XCTAssertNotNil(radar.label.wholeMatch(of: /Radar: Urgent: [0-9]+, On track: [0-9]+/), radar.label)
        XCTAssertFalse(isOpen())
        attachPage("en light 01 radar line", app)
        let place = radar.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: radar.frame.width / 2, dy: 20))
        place.tap()
        XCTAssertTrue(becomesTrue(within: 3, isOpen))
        let dot = app.buttons["radar-task-\(report)"].firstMatch
        XCTAssertTrue(dot.waitForExistence(timeout: 3))
        attachPage("en light 02 radar open", app)
        app.terminate()
        app.launch()
        XCTAssertTrue(radar.waitForExistence(timeout: 8))
        XCTAssertTrue(isOpen(), "The device must remember the open radar.")
        place.tap()
        XCTAssertTrue(becomesTrue(within: 3) { !isOpen() })

        drag(place, by: 160)
        XCTAssertTrue(becomesTrue(within: 3, isOpen), "A drag down must open the radar.")
        XCTAssertTrue(dot.waitForExistence(timeout: 3))
        let importance = dot.value as? String
        drag(dot.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), by: 90)
        XCTAssertTrue(becomesTrue(within: 3) { dot.value as? String != importance }, "A dot must keep its own drag.")
        XCTAssertTrue(isOpen())
        drag(app.staticTexts["Normal"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), by: -160)
        XCTAssertTrue(becomesTrue(within: 3) { !isOpen() }, "A drag up must close the radar.")
    }

    private func drag(_ start: XCUICoordinate, by distance: CGFloat) {
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)),
            withVelocity: 400, thenHoldForDuration: 0.1
        )
    }

    func testPagesChineseDark() {
        writesOnPages(longChineseTitle, "预约牙医", "yue")
        let app = launch(language: "zh-Hans", dark: true)
        let radar = app.buttons["planning-radar-switch"].firstMatch
        XCTAssertTrue(radar.waitForExistence(timeout: 8))
        XCTAssertNotNil(radar.label.wholeMatch(of: /雷达：紧急 [0-9]+ 项，从容 [0-9]+ 项/), radar.label)
        attachPage("zh dark 01 radar line", app)
        radar.tap()
        XCTAssertTrue(app.buttons["radar-task-\(report)"].firstMatch.waitForExistence(timeout: 3))
        attachPage("zh dark 02 radar open", app)
        radar.tap()
        checkSwitch(in: app, prefix: "zh dark", language: "zh-Hans")
        checkQuickAdd(in: app, prefix: "zh dark", language: "zh-Hans")
    }
    #else
    func testKeyboardEnglishLight() {
        var app: XCUIApplication?
        let start = { self.launch(language: "en", dark: false) }
        step("Page keys", in: &app, start: start) { checkPageKeys(in: $0) }
        step("Switch", in: &app, start: start) { checkSwitch(in: $0, prefix: "en light", language: "en") }
        step("Quick add", in: &app, start: start) { checkQuickAdd(in: $0, prefix: "en light", language: "en") }
    }

    private func checkPageKeys(in app: XCUIApplication) {
        let list = app.taskPlanningList
        XCTAssertTrue(list.waitForExistence(timeout: 8))
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(list.waitForNonExistence(timeout: 3))
        attachPage("en light 01 command 3", app)
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(app.buttons["schedule-breakdown-open"].firstMatch.waitForExistence(timeout: 3))
        app.typeKey("n", modifierFlags: .command)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(title.exists, "A page shortcut must not close the sheet.")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(title.waitForNonExistence(timeout: 3))
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(list.waitForNonExistence(timeout: 3))
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(list.waitForExistence(timeout: 3))
    }

    func testPagesChineseDark() {
        writesOnPages(longChineseTitle, "预约牙医", "yue")
        let app = launch(language: "zh-Hans", dark: true)
        attachPage("zh dark 01 tasks", app)
        checkSwitch(in: app, prefix: "zh dark", language: "zh-Hans")
        checkQuickAdd(in: app, prefix: "zh dark", language: "zh-Hans")
    }
    #endif

    /// Types a title without a tap on the field, and adds it with Return.
    private func checkQuickAdd(in app: XCUIApplication, prefix: String, language: String) {
        let english = language == "en"
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        let add = app.buttons["task-detail-save"].firstMatch
        let collapse = app.buttons["collapse-timer"].firstMatch
        if collapse.exists { activate(collapse) }
        if english { checkFullForm(title, in: app) }
        let place = app.staticTexts["task-add-place"].firstMatch
        activate(app.buttons["task-new"].firstMatch)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertFalse(add.isEnabled)
        #if os(iOS)
        // A new simulator first explains how to slide over the letters.
        let tip = app.buttons.matching(NSPredicate(format: "label IN {'Continue', '继续'}")).firstMatch
        if tip.waitForExistence(timeout: 1) {
            tip.tap()
            XCTAssertTrue(tip.waitForNonExistence(timeout: 3))
        }
        #endif
        attachPage("\(prefix) 06 quick add empty", app)
        #if os(iOS)
        if !english { checkReturnDuringChineseInput(title, in: app) }
        #endif
        let name = english ? "Book the dentist" : chineseText("预约牙医", onMac: "Book the dentist")
        writesOnPages(name)
        app.typeText(name)
        XCTAssertEqual(title.value as? String, name, "The title must have the focus.")
        XCTAssertEqual(place.text, english ? "Goes to On track, about 50m" : "会放在从容，约 50分钟")

        #if os(macOS)
        // The system shows its input source at the caret for a moment, and XCTest takes that for a dialog.
        XCTAssertTrue(app.buttons["InputSource"].firstMatch.waitForNonExistence(timeout: 10))
        #endif
        let day = app.descendants(matching: .any)["task-add-day"].firstMatch
        activate(day)
        let tomorrow = english ? "Tomorrow" : "明天"
        #if os(macOS)
        let item = app.menuItems[tomorrow].firstMatch
        #else
        let item = app.buttons[tomorrow].firstMatch
        #endif
        XCTAssertTrue(item.waitForExistence(timeout: 3))
        attachPage("\(prefix) 07 date menu", app)
        activate(item)
        XCTAssertTrue(place.text.contains(english ? "Later" : "稍后"), place.text)
        attachPage("\(prefix) 08 quick add", app)
        activate(app.buttons["task-detail-cancel"].firstMatch)
        let question = app.staticTexts[english ? "Add this task?" : "要添加这个任务吗？"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 3))
        attachPage("\(prefix) 08b unsaved question", app)
        activate(app.buttons.matching(NSPredicate(
            format: "identifier == 'leave-editor-keep' OR label IN {'Keep Editing', '继续编辑'}"
        )).firstMatch)
        XCTAssertTrue(question.waitForNonExistence(timeout: 3))
        title.typeText("\n")
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        // The task is due tomorrow, so the row of the Later page lights up for it.
        let later = app.buttons["tasks-later"].firstMatch
        XCTAssertTrue(becomesTrue(within: 5) { later.exists && later.isSelected })
        attachPage("\(prefix) 09 later row", app)
        XCTAssertTrue(later.isHittable, "The row of the Later page must be in view.")
    }

    /// More keeps what the small sheet holds, and only a form with something in it asks before it closes.
    private func checkFullForm(_ title: XCUIElement, in app: XCUIApplication) {
        let cancel = app.buttons["task-detail-cancel"].firstMatch
        app.openFullNewTaskForm()
        activate(cancel)
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "An untouched form must close at once.")
        activate(app.buttons["task-new"].firstMatch)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        app.typeText("Call the bank")
        activate(app.buttons["task-add-more"].firstMatch)
        XCTAssertTrue(app.descendants(matching: .any)["task-detail-form"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, "Call the bank")
        app.choose("Tomorrow")
        app.choose("Other Duration", from: "task-add-estimate")
        XCTAssertTrue(app.descendants(matching: .any)["task-estimate-minutes"].firstMatch.exists)
        attachPage("en light 05 full form", app)
        activate(cancel)
        activate(app.buttons.matching(NSPredicate(
            format: "identifier == 'leave-editor-discard' OR label == 'Discard'"
        )).firstMatch)
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
    }

    #if os(iOS)
    /// Return first takes the letters of an unfinished Chinese word. It must not add the task.
    private func checkReturnDuringChineseInput(_ title: XCUIElement, in app: XCUIApplication) {
        for letter in ["y", "u", "e"] { app.keyboards.keys[letter].firstMatch.tap() }
        let returnKey = app.keyboards.buttons.matching(NSPredicate(
            format: "identifier IN {'Return', 'Done'} OR label IN[c] {'确认', '选定', '换行', '完成', 'return', 'done', 'confirm'}"
        )).firstMatch
        XCTAssertTrue(returnKey.waitForExistence(timeout: 3), app.keyboards.debugDescription)
        attachPage("zh dark 06b Chinese input", app)
        returnKey.tap()
        XCTAssertFalse(title.waitForNonExistence(timeout: 1), "Return that ends Chinese input must not add.")
        XCTAssertEqual(title.value as? String, "yue")
        title.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3))
    }
    #endif

    private func checkSwitch(in app: XCUIApplication, prefix: String, language: String) {
        let play = app.buttons["focus-control-play.fill"].firstMatch
        let pause = app.buttons["focus-control-pause.fill"].firstMatch
        activate(app.buttons["task-timer-\(report)"].firstMatch)
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        attachPage("\(prefix) 03 long title", app)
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
        let text = app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", message, message)).firstMatch
        XCTAssertTrue(text.exists, app.debugDescription)
        attachPage("\(prefix) 04 switch question", app)
        activate(confirm)
        XCTAssertTrue(pause.waitForExistence(timeout: 5), "The other timer must run at once.")
        attachPage("\(prefix) 05 switched", app)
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
}

private extension XCUIElement {
    /// A text has its words in the label on iOS and in the value on the Mac.
    var text: String { label.isEmpty ? value as? String ?? "" : label }
}
#endif
