import XCTest

final class YishiTodayWidgetUITests: XCTestCase {
    private static let states = [
        "normal", "running", "overtime", "stepsAndMore", "longTitles", "early", "notStarted", "empty",
        "firstSession", "twelveSessions"
    ]

    private static let chineseTitles = [
        "regular": ["Skill", "Training", "写季度复盘报告", "Algorithm", "整理书桌", "给牙医打电话"],
        "long": [
            "准备给管理团队看的季度平台可靠性复盘报告和附录", "重写给新贡献者看的入门指南并补上截图",
            "比较归档迁移的几种存储方案和费用", "回复日程页面设计稿的全部反馈意见"
        ]
    ]

    @MainActor
    func testTodayWidgetStartsAndCompletesTasks() {
        continueAfterFailure = false
        let app = widgetApp(language: "en", mode: "live")
        // The seed tasks are due a few hours after launch, so in the evening none of them would be due today.
        app.launchArguments.append("--demo-morning")
        app.launch()
        let start = app.buttons["widget-task-start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        let title = start.label.replacingOccurrences(of: "Start focus on ", with: "")
        activate(start)

        let timer = app.staticTexts["today-widget-timer"]
        XCTAssertTrue(waitForText(timer, "\(title) 1500"))
        XCTAssertFalse(start.exists)
        XCTAssertTrue(element(containing: "In progress", in: app).exists)
        capture("Today widget running", app: app)

        activate(app.buttons.matching(identifier: "widget-task-complete")
            .matching(NSPredicate(format: "label == %@", "Complete \(title)")).firstMatch)
        XCTAssertTrue(waitForText(timer, "Ready"))
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(app.images["Completed"].firstMatch.exists)
        capture("Today widget completed", app: app)
    }

    @MainActor
    func testTodayWidgetPages() throws {
        for language in ["en", "zh-Hans"] {
            let app = widgetApp(language: language, mode: "pages")
            if language != "en" {
                let titles = try JSONEncoder().encode(Self.chineseTitles)
                app.launchEnvironment["YISHI_TODAY_WIDGET_TITLES"] = String(data: titles, encoding: .utf8)
            }
            app.launch()
            let page = app.descendants(matching: .any)["today-widget-page"].firstMatch
            let next = app.buttons["today-widget-next-page"]
            for state in Self.states {
                for appearance in ["light", "dark", "tinted", "largeText", "padMini"] {
                    let name = "\(state)-\(appearance)"
                    page.assertShowsPicture(name)
                    attach(page.screenshot(), name: "Today widget \(language) \(name)")
                    activate(next)
                }
            }
            app.terminate()
        }
    }

    #if os(iOS)
    @MainActor
    func testTodayLockScreenShapes() {
        let app = widgetApp(language: "en", mode: "lock-screen")
        app.launch()
        let page = app.descendants(matching: .any)["today-widget-page"].firstMatch
        let pages = [
            ("en_US", "Today: 3 focus sessions, 1 hour, 45 minutes in total, and one in progress"),
            ("zh_CN", "今天 3 次专注，共 1小时45分钟，有一次正在进行")
        ]
        for (language, sentence) in pages {
            for appearance in ["dark", "light"] {
                let name = "\(language)-\(appearance)"
                let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", name), object: page)
                XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed, name)
                // Each of the three shapes is one element that says the count, the time and that a session runs.
                let spoken = page.descendants(matching: .any).matching(NSPredicate(format: "label == %@", sentence))
                XCTAssertEqual(spoken.count, 3, name)
                attach(page.screenshot(), name: "Today Lock Screen shapes \(name)")
                app.buttons["today-widget-next-page"].tap()
            }
        }
    }

    @MainActor
    func testScheduleLinkReturnsToToday() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--seed-demo", "--demo-schedule", "--demo-no-animations", "-AppleLanguages", "(en)"]
        app.launch()
        app.tabBars.buttons["Schedule"].tap()
        let pager = app.scrollViews["schedule-pager"].firstMatch
        XCTAssertTrue(pager.waitForExistence(timeout: 8))
        let today = scheduleDate(in: app)
        pager.swipeLeft()
        let tomorrow = waitForScheduleDate(in: app, toLeave: today)
        app.tabBars.buttons["Tasks"].tap()

        XCUIDevice.shared.system.open(try XCTUnwrap(URL(string: "yishi://schedule")))
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 8))
        XCTAssertTrue(pager.waitForExistence(timeout: 8))
        XCTAssertEqual(waitForScheduleDate(in: app, toLeave: tomorrow), today)
        capture("Schedule opened from the widget link", app: app)
    }
    #endif

    @MainActor
    private func widgetApp(language: String, mode: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-no-animations", "-AppleLanguages", "(\(language))",
            "-AppleLocale", language == "en" ? "en_US" : "zh_CN"
        ]
        #if os(macOS)
        app.launchArguments += ["--mac-ui-test", "--mac-ui-test-reset"]
        #endif
        app.launchEnvironment["YISHI_WIDGET_TEST_ID"] = UUID().uuidString
        app.launchEnvironment["YISHI_TODAY_WIDGET"] = mode
        return app
    }

    @MainActor
    private func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        let matches = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)
        return app.descendants(matching: .any).matching(matches).firstMatch
    }

    @MainActor
    private func waitForText(_ element: XCUIElement, _ text: String) -> Bool {
        let matches = NSPredicate(format: "label == %@ OR value == %@", text, text)
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: matches, object: element)], timeout: 8) == .completed
    }

    @MainActor
    private func activate(_ button: XCUIElement) {
        #if os(macOS)
        button.click()
        #else
        button.tap()
        #endif
    }

    @MainActor
    private func capture(_ name: String, app: XCUIApplication) {
        #if os(macOS)
        // An app screenshot on the Mac covers the whole display, including other apps.
        attach(app.windows.firstMatch.screenshot(), name: name)
        #else
        attach(app.screenshot(), name: name)
        #endif
    }

    @MainActor
    private func attach(_ screenshot: XCUIScreenshot, name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension XCUIElement {
    /// A predicate expectation looks only once per second, so it is asked only when the picture is not there yet.
    @MainActor
    func assertShowsPicture(_ name: String) {
        if exists, label == name { return }
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", name), object: self)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed, name)
    }
}
