import XCTest

#if DEBUG
@MainActor
final class YishiDailyTaskOrderUITests: XCTestCase {
    func testEnglishLight() { exerciseOrder(language: "en", dark: false) }
    func testEnglishDark() { exerciseOrder(language: "en", dark: true) }
    func testChineseLight() { exerciseOrder(language: "zh-Hans", dark: false) }
    func testChineseDark() { exerciseOrder(language: "zh-Hans", dark: true) }

    private func exerciseOrder(language: String, dark: Bool) {
        continueAfterFailure = false
        let app = launch(language: language, dark: dark)
        let overdue = app.buttons["task-details-11111111-1111-1111-1111-111111111111"]
        let dueToday = app.buttons["task-details-22222222-2222-2222-2222-222222222222"]
        let handle = app.descendants(matching: .any)["task-reorder-22222222-2222-2222-2222-222222222222"].firstMatch
        let undated = app.buttons["task-details-33333333-3333-3333-3333-333333333333"]
        let dueTomorrow = app.buttons["task-details-44444444-4444-4444-4444-444444444444"]
        let restore = app.buttons["task-restore-automatic-order"].firstMatch
        let newTaskTitle = language == "en" ? "Review and submit expense receipts" : unicodeExpenseTitle
        let newTask = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "task-details-", newTaskTitle
        )).firstMatch
        let evidence = "today-order-\(language)-\(dark ? "dark" : "light")"

        assertHero(overdue)
        XCTAssertFalse(restore.exists)
        assertRows([overdue, dueToday, undated])
        capture("\(evidence)-automatic", in: app)

        drag(handle, onto: overdue)
        let didReorder = restore.waitForExistence(timeout: 5)
        if !didReorder { capture("\(evidence)-drop-failed", in: app) }
        XCTAssertTrue(didReorder, "Dropping the Today task onto the overdue row should enable restore.")
        XCTAssertEqual(restore.label, language == "en" ? "Restore automatic order" : unicodeRestoreTitle)
        assertHero(dueToday)
        assertRows([dueToday, overdue, undated])
        capture("\(evidence)-manual-with-restore", in: app)

        activate(app.buttons["task-test-add-due"].firstMatch)
        assertRows([dueToday, overdue, newTask, undated])
        capture("\(evidence)-new-task-appended", in: app)

        activate(restore)
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
        assertHero(newTask)
        capture("\(evidence)-restored", in: app)

        drag(handle, onto: newTask)
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        assertHero(dueToday)
        activate(app.buttons["task-test-advance-day"].firstMatch)
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
        assertHero(newTask)
        XCTAssertTrue(dueTomorrow.waitForExistence(timeout: 5))
        capture("\(evidence)-next-day", in: app)
    }

    private func launch(language: String, dark: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-today-order", "--demo-later-clock-control", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ]
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
    }

    private func drag(_ source: XCUIElement, onto destination: XCUIElement) {
        XCTAssertTrue(source.isHittable && destination.isHittable)
        let start = source.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5))
        let end = destination.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.25))
        #if os(macOS)
        start.click(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
        #else
        start.press(forDuration: 0.65, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
        #endif
    }

    private func assertHero(_ row: XCUIElement) {
        let hero = NSPredicate { _, _ in row.exists && row.label.lowercased().contains("next #1") }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: hero, object: nil)], timeout: 5), .completed)
    }

    private func assertRows(_ rows: [XCUIElement]) {
        for row in rows { XCTAssertTrue(row.waitForExistence(timeout: 5)) }
        for (above, below) in zip(rows, rows.dropFirst()) {
            XCTAssertLessThan(above.frame.midY, below.frame.midY, "\(above.label) should be above \(below.label)")
        }
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5) && element.isHittable)
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        #if os(macOS)
        let image = app.mainTestWindow.screenshot()
        #else
        let image = app.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private let unicodeExpenseTitle = "确认报销发票并提交审批"
    private let unicodeRestoreTitle = "恢复自动排序"
}
#endif
