import XCTest

#if DEBUG
@MainActor
final class YishiQueueBudgetUITests: XCTestCase {
    func testEnglishLight() { verifyQueueBudget(language: "en", dark: false) }
    func testChineseDark() { verifyQueueBudget(language: "zh-Hans", dark: true) }

    private struct Labels {
        let english: Bool

        var weekly: String { english ? "Weekly" : "每周" }
        var daily: String { english ? "Daily" : "每日" }
        var none: String { english ? "None" : "无" }
        var noBudget: String { english ? "No budget" : "不设预算" }
        var reading: String { english ? "Reading" : "读书" }
        var podcasts: String { english ? "Audio Podcasts" : "播客精听" }
        var newQueue: String { english ? "New Queue" : "新建队列" }
        var piano: String { english ? "Piano Practice" : "钢琴练习" }
        var newName: String { "A New Queue" }
        var changedName: String { "Books" }
        var done: String { english ? "Done" : "完成" }
        var weeklyFocus: String { english ? "This week: 40m" : "本周 40分钟" }

        func openQueue(_ name: String) -> String { english ? "Open queue \(name)" : "打开队列 \(name)" }
    }

    private func verifyQueueBudget(language: String, dark: Bool) {
        continueAfterFailure = false
        let labels = Labels(english: language == "en")
        let variant = "\(language)-\(dark ? "dark" : "light")"
        writesOnPages(labels.newName, labels.changedName)
        let app = launch(language: language, dark: dark)
        defer { app.terminate() }

        assertSuggestions(in: app, labels: labels, hasUnbudgetedSuggestion: false)
        XCTAssertFalse(noBudgetCaption(in: app, labels: labels).exists)
        capture("\(variant)-suggestions-budgeted", in: app)
        if labels.english { openQueueFromItsName(in: app, labels: labels) }

        showQueueOverview(in: app, labels: labels)
        createUnbudgetedQueue(in: app, labels: labels, variant: variant)
        let created = app.buttons[labels.openQueue(labels.newName)]
        reveal(created, in: app)
        XCTAssertEqual(created.value as? String, labels.english ? "This week: 0m" : "本周 0分钟")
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
        XCTAssertTrue(showedNoBudgetCaption)
        // The way back to a budget shows the first pages again, so only the English flow takes it.
        guard labels.english else { return }

        showQueueOverview(in: app, labels: labels)
        reveal(reading, in: app)
        activate(reading)
        openSettings(in: app, labels: labels)
        selectPeriod(labels.weekly, in: app)
        XCTAssertTrue(duration.waitForExistence(timeout: 5))
        XCTAssertFalse(element("queue-no-budget-footer", in: app).exists)
        capture("\(variant)-settings-restored", in: app)
        changeNameAndColor(in: app, labels: labels)
        let restoredBudgetProgress = element("queue-detail-budget-progress", in: app).waitForExistence(timeout: 5)
        let removedWeeklyFocus = !weeklyFocus.exists
        capture("\(variant)-detail-budget-restored", in: app)

        returnFromDetail(in: app, labels: labels)
        let renamed = app.buttons[labels.openQueue(labels.changedName)]
        reveal(renamed, in: app)
        capture("\(variant)-queue-card-budget-restored", in: app)
        XCTAssertEqual(renamed.value as? String, savedBudgetProgress)
        XCTAssertTrue(restoredBudgetProgress)
        XCTAssertTrue(removedWeeklyFocus)
    }

    /// An empty name keeps the old one. Done saves the new one.
    private func changeNameAndColor(in app: XCUIApplication, labels: Labels) {
        let name = app.textFields["queue-name"].firstMatch
        let color = app.buttons["queue-color-sage"].firstMatch
        XCTAssertFalse(color.isSelected)
        activate(color)
        XCTAssertTrue(color.isSelected)
        clear(name, in: app)
        name.typeText("\n")
        XCTAssertEqual(name.value as? String, labels.reading)
        clear(name, in: app)
        name.typeText(labels.changedName)
        capture("settings-new-name", in: app)
        closeSettings(in: app, labels: labels)
    }

    private func clear(_ field: XCUIElement, in app: XCUIApplication) {
        #if os(macOS)
        activate(field)
        app.typeKey("a", modifierFlags: .command)
        app.typeKey(.delete, modifierFlags: [])
        #else
        // A tap at the end puts the insertion point behind the text.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (field.value as? String ?? "").count))
        #endif
    }

    private func openQueueFromItsName(in app: XCUIApplication, labels: Labels) {
        activate(app.buttons[labels.openQueue(labels.podcasts)].firstMatch)
        XCTAssertTrue(element("queue-detail-list", in: app).waitForExistence(timeout: 5))
        activate(app.buttons[labels.done].firstMatch)
        XCTAssertTrue(element("queue-detail-list", in: app).waitForNonExistence(timeout: 5))
    }

    private func createUnbudgetedQueue(in app: XCUIApplication, labels: Labels, variant: String) {
        activate(app.buttons[labels.newQueue].firstMatch)
        capture("\(variant)-create-weekly", in: app)
        selectPeriod(labels.daily, in: app)
        capture("\(variant)-create-daily", in: app)
        selectPeriod(labels.none, in: app)
        assertBudgetDisabled(in: app)
        capture("\(variant)-create-none", in: app)
        let name = app.textFields["queue-name"].firstMatch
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
        let settings = labels.english ? "Queue Settings" : "队列设置"
        activate(element(labels.english ? "Queue Actions" : "队列操作", in: app))
        #if os(macOS)
        activate(app.menuItems[settings].firstMatch)
        #else
        XCTAssertFalse(element("queue-budget-duration", in: app).exists, "The goal belongs to the settings.")
        activate(app.buttons[settings].firstMatch)
        XCTAssertTrue(app.navigationBars[settings].waitForExistence(timeout: 5))
        #endif
    }

    private func closeSettings(in app: XCUIApplication, labels: Labels) {
        #if os(macOS)
        let done = app.buttons[labels.done].firstMatch
        #else
        let done = app.navigationBars[labels.english ? "Queue Settings" : "队列设置"].buttons[labels.done].firstMatch
        #endif
        activate(done)
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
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
        activate(app.radioButtons[label].firstMatch)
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
            for _ in 0..<3 where !element.isHittable(in: overview) {
                overview.scroll(byDeltaX: 0, deltaY: -300)
            }
        }
        #else
        for _ in 0..<3 where !element.isHittable { app.swipeUp() }
        #endif
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        element.assertHittable()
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
        attachPage(name, app)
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
