import XCTest

#if DEBUG
@MainActor
final class YishiQueueBudgetUITests: XCTestCase {
    func testEnglishLight() { verifyQueueBudget(language: "en", dark: false) }
    func testEnglishDark() { verifyQueueBudget(language: "en", dark: true) }
    func testChineseLight() { verifyQueueBudget(language: "zh-Hans", dark: false) }
    func testChineseDark() { verifyQueueBudget(language: "zh-Hans", dark: true) }

    private struct Labels {
        let english: Bool

        var weekly: String { english ? "Weekly" : "按周" }
        var daily: String { english ? "Daily" : "按天" }
        var none: String { english ? "None" : "不设" }
        var noBudget: String { english ? "No budget" : "不设预算" }
        var reading: String { english ? "Reading" : "读书" }
        var podcasts: String { english ? "Audio Podcasts" : "播客精听" }
        var newQueue: String { english ? "New Queue" : "新建队列" }
        var piano: String { english ? "Piano Practice" : "钢琴练习" }
        var newName: String { "A New Queue" }
        var done: String { english ? "Done" : "完成" }
        var weeklyFocus: String { english ? "This week: 40m" : "本周 40分" }

        func openQueue(_ name: String) -> String { english ? "Open queue \(name)" : "打开队列 \(name)" }
    }

    private func verifyQueueBudget(language: String, dark: Bool) {
        continueAfterFailure = false
        let labels = Labels(english: language == "en")
        let variant = "\(language)-\(dark ? "dark" : "light")"
        let app = launch(language: language, dark: dark)
        defer { app.terminate() }

        assertSuggestions(in: app, labels: labels, hasUnbudgetedSuggestion: false)
        XCTAssertFalse(noBudgetCaption(in: app, labels: labels).exists)
        capture("\(variant)-suggestions-budgeted", in: app)

        showQueueOverview(in: app, labels: labels)
        createUnbudgetedQueue(in: app, labels: labels, variant: variant)
        let created = app.buttons[labels.openQueue(labels.newName)]
        reveal(created, in: app)
        XCTAssertEqual(created.value as? String, labels.english ? "This week: 0m" : "本周 0分")
        capture("\(variant)-created-queue-card", in: app)

        let reading = app.buttons[labels.openQueue(labels.reading)]
        reveal(reading, in: app)
        let savedBudgetProgress = reading.value as? String
        XCTAssertFalse(savedBudgetProgress?.isEmpty ?? true)
        capture("\(variant)-queue-card-budget-before", in: app)
        activate(reading)
        openSettings(in: app, labels: labels)
        let duration = element("queue-budget-duration", in: app)
        XCTAssertTrue(duration.waitForExistence(timeout: 5))
        capture("\(variant)-settings-weekly", in: app)
        selectPeriod(labels.none, in: app)
        assertBudgetDisabled(in: app)
        capture("\(variant)-settings-none", in: app)
        closeSettings(in: app, labels: labels)

        let weeklyFocus = element("queue-detail-weekly-focus", in: app)
        XCTAssertTrue(weeklyFocus.waitForExistence(timeout: 5))
        XCTAssertTrue([weeklyFocus.label, weeklyFocus.value as? String].contains(labels.weeklyFocus))
        XCTAssertFalse(element("queue-detail-budget-progress", in: app).exists)
        capture("\(variant)-detail-weekly-focus", in: app)

        returnFromDetail(in: app, labels: labels)
        #if os(iOS)
        app.swipeDown()
        #endif
        capture("\(variant)-queue-budget-summary", in: app)

        reveal(reading, in: app)
        XCTAssertEqual(reading.value as? String, labels.weeklyFocus)
        capture("\(variant)-queue-card-weekly-focus", in: app)

        showTasks(in: app, labels: labels)
        assertSuggestions(in: app, labels: labels, hasUnbudgetedSuggestion: true)
        let showedNoBudgetCaption = noBudgetCaption(in: app, labels: labels).waitForExistence(timeout: 3)
        capture("\(variant)-suggestions-with-no-budget", in: app)

        showQueueOverview(in: app, labels: labels)
        reveal(reading, in: app)
        activate(reading)
        openSettings(in: app, labels: labels)
        selectPeriod(labels.weekly, in: app)
        XCTAssertTrue(duration.waitForExistence(timeout: 5))
        XCTAssertFalse(element("queue-no-budget-footer", in: app).exists)
        capture("\(variant)-settings-restored", in: app)
        closeSettings(in: app, labels: labels)
        let restoredBudgetProgress = element("queue-detail-budget-progress", in: app).waitForExistence(timeout: 5)
        let removedWeeklyFocus = !weeklyFocus.exists
        capture("\(variant)-detail-budget-restored", in: app)

        returnFromDetail(in: app, labels: labels)
        reveal(reading, in: app)
        capture("\(variant)-queue-card-budget-restored", in: app)
        XCTAssertEqual(reading.value as? String, savedBudgetProgress)
        XCTAssertTrue(restoredBudgetProgress)
        XCTAssertTrue(removedWeeklyFocus)
        XCTAssertTrue(showedNoBudgetCaption)
    }

    private func createUnbudgetedQueue(in app: XCUIApplication, labels: Labels, variant: String) {
        activate(app.buttons[labels.newQueue].firstMatch)
        capture("\(variant)-create-weekly", in: app)
        selectPeriod(labels.daily, in: app)
        capture("\(variant)-create-daily", in: app)
        selectPeriod(labels.none, in: app)
        assertBudgetDisabled(in: app)
        capture("\(variant)-create-none", in: app)
        let name = app.textFields["queue-create-name"].firstMatch
        activate(name)
        name.typeText(labels.newName)
        activate(app.buttons[labels.english ? "Create" : "创建"].firstMatch)
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
    }

    private func assertBudgetDisabled(in app: XCUIApplication) {
        XCTAssertTrue(element("queue-no-budget-footer", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(element("queue-budget-duration", in: app).exists)
    }

    private func assertSuggestions(in app: XCUIApplication, labels: Labels, hasUnbudgetedSuggestion: Bool) {
        let prefix = labels.english ? "Start focusing on " : "开始专注队列 "
        let suggestions = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix))
        reveal(suggestions.firstMatch, in: app)
        XCTAssertEqual(suggestions.count, 2)
        let first = suggestions.element(boundBy: 0)
        let second = suggestions.element(boundBy: 1)
        XCTAssertTrue(first.label.contains(labels.podcasts))
        let expectedSecond = hasUnbudgetedSuggestion ? labels.piano : labels.reading
        XCTAssertTrue(second.label.contains(expectedSecond), second.label)
        XCTAssertLessThan(first.frame.midY, second.frame.midY)
    }

    private func noBudgetCaption(in app: XCUIApplication, labels: Labels) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", labels.noBudget, labels.noBudget))
            .firstMatch
    }

    private func openSettings(in app: XCUIApplication, labels: Labels) {
        #if os(macOS)
        activate(element(labels.english ? "Queue Actions" : "队列操作", in: app))
        activate(app.menuItems[labels.english ? "Queue Settings" : "队列设置"].firstMatch)
        #endif
    }

    private func closeSettings(in app: XCUIApplication, labels: Labels) {
        #if os(macOS)
        let done = app.buttons[labels.done].firstMatch
        activate(done)
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        #endif
    }

    private func returnFromDetail(in app: XCUIApplication, labels: Labels) {
        #if os(macOS)
        activate(element("queue-overview-back", in: app))
        #else
        activate(app.buttons[labels.done].firstMatch)
        #endif
    }

    private func showQueueOverview(in app: XCUIApplication, labels: Labels) {
        #if os(macOS)
        activate(element("sidebar-queue", in: app))
        #else
        activate(app.tabBars.buttons[labels.english ? "Queue" : "队列"])
        #endif
    }

    private func showTasks(in app: XCUIApplication, labels: Labels) {
        #if os(macOS)
        activate(app.taskSidebarRow)
        #else
        activate(app.tabBars.buttons[labels.english ? "Tasks" : "任务"])
        #endif
    }

    private func selectPeriod(_ label: String, in app: XCUIApplication) {
        #if os(macOS)
        let radio = app.radioButtons[label].firstMatch
        activate(radio.exists ? radio : app.buttons[label].firstMatch)
        #else
        activate(app.buttons[label].firstMatch)
        #endif
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        #if os(macOS)
        let overview = app.descendants(matching: .any)["queue-overview"].firstMatch
        if overview.exists {
            for _ in 0..<3 where !element.isHittable {
                overview.scroll(byDeltaX: 0, deltaY: -300)
            }
        }
        #else
        for _ in 0..<3 where !element.isHittable { app.swipeUp() }
        #endif
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        XCTAssertTrue(element.isHittable)
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        #if os(macOS)
        let attachment = XCTAttachment(screenshot: app.mainTestWindow.screenshot())
        #else
        let attachment = XCTAttachment(screenshot: app.screenshot())
        #endif
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launch(language: String, dark: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-optional-queue-budget", "--demo-scroll-candidates",
            dark ? "--demo-dark" : "--demo-light",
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
}
#endif
