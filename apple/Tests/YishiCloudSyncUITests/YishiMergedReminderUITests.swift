#if (os(iOS) && targetEnvironment(simulator)) || (DEBUG && os(macOS))
import XCTest

private let reminderTitles = [
    "File the quarterly expense report with supporting receipts",
    "Review the database chapter on transaction isolation",
    "Prepare the offline test cases for duration estimates"
]

@MainActor
private func assertLaterReminderStaysHighlighted(in app: XCUIApplication, row: XCUIElement) {
    let list = app.taskPlanningList
    let laterLabel = NSPredicate(format: "label BEGINSWITH %@", "Later · ")
    #if os(macOS)
    let later = app.disclosureTriangles.matching(laterLabel).firstMatch
    list.scroll(byDeltaX: 0, deltaY: -420)
    for _ in 0..<3 where !later.isHittable(in: list) { list.scroll(byDeltaX: 0, deltaY: -300) }
    #else
    let later = app.buttons.matching(laterLabel).firstMatch
    list.swipeUp()
    for _ in 0..<3 where !later.isHittable { list.swipeUp() }
    #endif
    later.assertHittable("Scroll to the Later disclosure")
    XCTAssertTrue(row.waitForExistence(timeout: 5), "The reminder should have expanded Later")
    XCTAssertTrue(row.isSelected, "Browsing Tasks cleared the reminder highlight")
    #if os(macOS)
    let toggle = later.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 26, dy: 6))
    toggle.click()
    #else
    later.tap()
    #endif
    XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    #if os(macOS)
    toggle.click()
    #else
    later.tap()
    #endif
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    XCTAssertTrue(row.isSelected, "Toggling Later cleared the reminder highlight")
}
#endif

#if os(iOS) && targetEnvironment(simulator)
@MainActor
final class YishiMergedReminderUITests: XCTestCase {

    func testEnglishLight() {
        let app = verifyMerged(language: "en", dark: false, browsing: true)
        // The rest does not depend on each other, so one failure must not hide another.
        continueAfterFailure = true
        assertLaterReminderStaysHighlighted(in: app, row: reminderRow(titled: reminderTitles[2], in: app))
        for _ in 0..<3 { app.taskPlanningList.swipeDown() }
        let first = reminderRow(titled: reminderTitles[0], in: app)
        XCTAssertTrue(first.isSelected, "Browsing Tasks cleared the highlight of the first reminder")
        first.tap()
        let cancel = app.buttons["task-detail-cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5))
        for title in reminderTitles {
            let row = reminderRow(titled: title, in: app)
            // The last one is in Later, below the first screen.
            for _ in 0..<4 where !row.exists { app.taskPlanningList.swipeUp() }
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            XCTAssertFalse(row.isSelected, "Reminder highlight remained after editing a task")
        }
    }

    /// One task is completed before the reminder is due, so the delivered reminder names the two that are left.
    /// It opens Tasks while the Completed page is in front.
    func testChineseDark() { verifyMerged(language: "zh-Hans", dark: true, completing: 1) }

    func testCompletingTwoRestoresSingleReminderActions() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        complete(reminderTitles.prefix(2), in: app)
        let alert = deliveredNotification(containing: reminderTitles[2], inBackground: false)
        alert.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5)).press(forDuration: 1)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(element(containing: "Due today at", in: springboard).exists)
        XCTAssertTrue(springboard.buttons["Start Timer"].waitForExistence(timeout: 5))
        XCTAssertTrue(springboard.buttons["Remind Again in 10 Minutes"].exists)
        XCTAssertTrue(springboard.buttons["Mark Complete"].exists)
        capture("single-expanded")
    }

    @discardableResult
    private func verifyMerged(
        language: String, dark: Bool, completing: Int = 0, browsing: Bool = false
    ) -> XCUIApplication {
        continueAfterFailure = false
        let app = launch(language: language, dark: dark, browsing: browsing)
        let titles = language == "en" ? reminderTitles : [
            "整理本季度差旅报销单并附上所有对应的电子发票",
            "复习数据库事务隔离级别并核对章节中的并发示例",
            "准备估时功能的离线测试用例并记录预期的评估结果"
        ]
        complete(titles.prefix(completing), in: app)
        let completedPage = app.descendants(matching: .any)["completed-tasks-scroll"].firstMatch
        if completing > 0 {
            let link = app.buttons["tasks-completed"].firstMatch
            for _ in 0..<4 where !(link.exists && link.isHittable) { app.taskPlanningList.swipeUp() }
            link.tap()
            XCTAssertTrue(completedPage.waitForExistence(timeout: 5))
        } else {
            let queue = app.tabBars.buttons[language == "en" ? "Queue" : "队列"]
            queue.tap()
            XCTAssertTrue(queue.isSelected)
        }
        let title = language == "en" ? "\(3 - completing) tasks due" : "\(3 - completing) 件事到时间了"
        let alert = deliveredNotification(containing: title)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let banners = springboard.descendants(matching: .any).matching(identifier: alert.identifier)
        let reminder = NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@",
                                   title, titles[0], titles[1], titles[2])
        XCTAssertEqual(banners.matching(reminder).count, 1)
        // The system exposes the banner in accessibility before its entrance animation finishes.
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        capture("merged-collapsed")
        alert.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5)).press(forDuration: 1)
        let expectedList = Array(titles.dropFirst(completing)).formatted(
            .list(type: .and, width: .standard).locale(Locale(identifier: language))
        )
        XCTAssertTrue(element(containing: expectedList, in: springboard).waitForExistence(timeout: 3))
        XCTAssertFalse(springboard.buttons["Start Timer"].exists)
        XCTAssertFalse(springboard.buttons["Remind Again in 10 Minutes"].exists)
        XCTAssertFalse(springboard.buttons["Mark Complete"].exists)
        XCTAssertFalse(springboard.buttons["开始计时"].exists)
        XCTAssertFalse(springboard.buttons["10 分钟后再提醒"].exists)
        XCTAssertFalse(springboard.buttons["标记完成"].exists)
        capture("merged-expanded")
        let open = springboard.buttons["Open"].firstMatch
        if open.exists {
            open.tap()
        } else {
            element(containing: title, in: springboard).tap()
            if open.waitForExistence(timeout: 3) { open.tap() }
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 8))
        let initiallyVisible = browsing ? titles.prefix(2) : titles.dropFirst(completing)
        for task in initiallyVisible {
            let row = reminderRow(titled: task, in: app)
            let selected = NSPredicate { _, _ in row.exists && row.isSelected }
            let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: nil)], timeout: 8)
            XCTAssertEqual(result, .completed, "Missing highlighted task \(task)")
        }
        attachPage("merged-tasks", app)
        if completing > 0 {
            XCTAssertTrue(completedPage.waitForNonExistence(timeout: 5))
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.5))
            for task in initiallyVisible {
                XCTAssertTrue(reminderRow(titled: task, in: app).isSelected, "Leaving Completed cleared the highlight")
            }
        }
        return app
    }

    private func reminderRow(titled title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "task-details-", title
        )).firstMatch
    }

    private func launch(language: String, dark: Bool, browsing: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-merged-reminders", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_US" : "zh_CN"
        ]
        if browsing { app.launchArguments.append("--demo-reminder-browsing") }
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        allow.answerIfAsked(within: 12)
        XCTAssertTrue(app.buttons["task-new"].waitForExistence(timeout: 5))
        return app
    }

    private func complete(_ tasks: ArraySlice<String>, in app: XCUIApplication) {
        for task in tasks {
            let button = app.buttons.matching(NSPredicate(
                format: "label IN %@", ["Mark \(task) complete", "标记完成 \(task)"]
            )).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
        }
    }

    private func deliveredNotification(containing title: String, inBackground: Bool = true) -> XCUIElement {
        if inBackground { XCUIDevice.shared.press(.home) }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = element(containing: title, in: springboard)
        XCTAssertTrue(alert.waitForExistence(timeout: 60), springboard.debugDescription)
        return alert
    }

    private func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif

#if DEBUG && os(macOS)
@MainActor
final class YishiMacMergedReminderUITests: XCTestCase {
    func testDeliveredReminderOpensTasksAndHighlightsItsMembers() throws {
        continueAfterFailure = false
        let app = try launchReminders(["--demo-merged-reminders", "--demo-reminder-browsing", "--demo-tab=queue"])
        let open = app.buttons["open-delivered-reminder"]
        XCTAssertTrue(open.waitForExistence(timeout: 65))
        let system = XCUIApplication(bundleIdentifier: "com.apple.notificationcenterui")
        let banner = system.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "3 tasks due", reminderTitles[0])
        ).firstMatch
        if banner.exists && banner.isHittable { capture("mac-merged-banner", screenshot: banner.screenshot()) }
        XCTAssertEqual(displayedText(app.staticTexts["delivered-reminder-count"]), "1")
        XCTAssertEqual(displayedText(app.staticTexts["delivered-reminder-title"]), "3 tasks due")
        XCTAssertEqual(
            displayedText(app.staticTexts["delivered-reminder-body"]),
            reminderTitles.formatted(.list(type: .and, width: .standard).locale(Locale(identifier: "en")))
        )
        XCTAssertEqual(displayedText(app.staticTexts["delivered-reminder-category"]), "yishi.task-reminder.merged")
        XCTAssertFalse(app.buttons["delivered-reminder-yishi.reminder.start"].exists)
        XCTAssertFalse(app.buttons["delivered-reminder-yishi.reminder.postpone"].exists)
        XCTAssertFalse(app.buttons["delivered-reminder-yishi.reminder.complete"].exists)

        open.click()
        let rows = reminderTitles.map { reminderRow(titled: $0, in: app) }
        // The checks from here on do not depend on each other.
        continueAfterFailure = true
        for (title, row) in zip(reminderTitles, rows) {
            let selected = NSPredicate { _, _ in row.exists && row.isSelected }
            let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: nil)], timeout: 8)
            XCTAssertEqual(result, .completed, "Missing highlighted task \(title). \(app.debugDescription)")
        }
        capture("mac-merged-tasks", screenshot: app.mainTestWindow.screenshot())
        assertLaterReminderStaysHighlighted(in: app, row: rows[2])

        let settings = app.descendants(matching: .any)["sidebar-settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.click()
        XCTAssertTrue(app.buttons["task-new"].waitForNonExistence(timeout: 5))
        app.descendants(matching: .any)["sidebar-tasks"].firstMatch.click()
        XCTAssertTrue(app.buttons["task-new"].waitForExistence(timeout: 5))
        for row in rows {
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            XCTAssertFalse(row.isSelected, "Reminder highlight replayed when returning to Tasks")
        }
    }

    private func reminderRow(titled title: String, in app: XCUIApplication) -> XCUIElement {
        let matchingDetails = NSPredicate(
            format: "identifier BEGINSWITH %@ AND (label CONTAINS %@ OR title CONTAINS %@ OR value CONTAINS %@)",
            "task-details-", title, title, title
        )
        return app.buttons.matching(matchingDetails).firstMatch
    }

    func testSingleReminderActionsFromDeliveredRecords() throws {
        continueAfterFailure = false
        let app = try launchReminders(["--demo-reminders"])
        let start = app.buttons["delivered-reminder-yishi.reminder.start"]
        let complete = app.buttons["delivered-reminder-yishi.reminder.complete"]
        let title = app.staticTexts["delivered-reminder-title"]
        let body = app.staticTexts["delivered-reminder-body"]
        XCTAssertTrue(start.waitForExistence(timeout: 35))
        XCTAssertTrue(complete.exists)
        XCTAssertTrue(app.buttons["delivered-reminder-yishi.reminder.postpone"].exists)
        XCTAssertEqual(displayedText(title), "Finalize DynamoDB single-table design")
        XCTAssertTrue(displayedText(body).hasPrefix("Due today at"), displayedText(body))
        XCTAssertEqual(displayedText(app.staticTexts["delivered-reminder-category"]), "yishi.task-reminder")
        start.click()
        let collapse = app.buttons["collapse-timer"]
        XCTAssertTrue(collapse.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Finalize DynamoDB single-table design"].exists)
        collapse.click()

        XCTAssertTrue(complete.waitForExistence(timeout: 75))
        XCTAssertEqual(displayedText(title), "Write offline tests for AI estimates")
        complete.click()
        let row = app.buttons["task-complete-22222222-2222-2222-2222-222222222222"]
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertFalse(collapse.exists)
    }

    private func launchReminders(_ arguments: [String]) throws -> XCUIApplication {
        let bundleIdentifier = "com.yepengfan.yishi.merged-reminder-proof"
        try XCTSkipUnless(
            Bundle(for: Self.self).bundleIdentifier == "\(bundleIdentifier).uitests",
            "Run with the isolated notification proof bundle identifier."
        )
        let app = XCUIApplication(bundleIdentifier: bundleIdentifier)
        app.launchArguments = [
            "--seed-demo", "--demo-reminder-delivery-probe",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ] + arguments
        app.launchMacUITest()
        return app
    }

    private func displayedText(_ text: XCUIElement) -> String {
        (text.value as? String) ?? text.label
    }

    private func capture(_ name: String, screenshot: XCUIScreenshot) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
