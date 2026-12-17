import XCTest

#if DEBUG
@MainActor
final class YishiDailyTaskOrderUITests: XCTestCase {
    func testEnglishLight() { exerciseOrder(language: "en", dark: false) }
    func testEnglishDark() { exerciseOrder(language: "en", dark: true) }
    func testChineseLight() { exerciseOrder(language: "zh-Hans", dark: false) }
    func testChineseDark() { exerciseOrder(language: "zh-Hans", dark: true) }

    #if os(iOS)
    func testCardLiftAndContextMenu() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let overdue = app.buttons["task-details-11111111-1111-1111-1111-111111111111"]
        let dueToday = app.buttons["task-details-22222222-2222-2222-2222-222222222222"]
        let restore = app.buttons["task-restore-automatic-order"]

        assertHero(overdue)
        dueToday.press(forDuration: 1)
        let editTask = app.buttons["Edit Task"].firstMatch
        let menuOpened = editTask.waitForExistence(timeout: 5)
        capture(menuOpened ? "card-hold-context-menu" : "card-hold-no-context-menu", in: app)
        XCTAssertTrue(menuOpened, "Holding the task title should open the native context menu.")
        app.staticTexts["Tasks"].firstMatch.tap()
        XCTAssertTrue(editTask.waitForNonExistence(timeout: 5))

        for attempt in 1...3 {
            drag(dueToday, onto: overdue)
            let didReorder = restore.waitForExistence(timeout: 5)
            capture(didReorder ? "card-lift-reordered-\(attempt)" : "card-lift-failed-\(attempt)", in: app)
            XCTAssertTrue(didReorder, "Title drag attempt \(attempt) should enable restore.")
            assertHero(dueToday)
            activate(restore)
            assertHero(overdue)
        }
    }
    #endif

    private func exerciseOrder(language: String, dark: Bool) {
        continueAfterFailure = false
        let app = launch(language: language, dark: dark)
        let overdue = app.buttons["task-details-11111111-1111-1111-1111-111111111111"]
        let dueToday = app.buttons["task-details-22222222-2222-2222-2222-222222222222"]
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

        drag(dueToday, onto: overdue)
        let didReorder = restore.waitForExistence(timeout: 5)
        if !didReorder { capture("\(evidence)-drop-failed", in: app) }
        XCTAssertTrue(didReorder, "Dropping the Today task onto the overdue row should enable restore.")
        XCTAssertEqual(restore.label, language == "en" ? "Restore automatic order" : unicodeRestoreTitle)
        assertHero(dueToday)
        assertRows([dueToday, overdue, undated])
        capture("\(evidence)-manual-with-restore", in: app)

        addTaskDueToday(newTaskTitle, in: app)
        assertRows([dueToday, overdue, newTask, undated])
        XCTAssertTrue(newTask.label.contains(language == "en" ? "Today" : unicodeTodayTitle), newTask.label)
        capture("\(evidence)-new-task-appended", in: app)

        activate(restore)
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
        assertHero(overdue)
        capture("\(evidence)-restored", in: app)

        drag(dueToday, onto: overdue)
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        assertHero(dueToday)
        activate(app.buttons["task-test-advance-day"].firstMatch)
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
        assertHero(overdue)
        XCTAssertTrue(dueTomorrow.waitForExistence(timeout: 5))
        let backToNext = app.buttons[language == "en" ? "Back to Next" : unicodeBackToNextTitle].firstMatch
        if backToNext.exists {
            activate(backToNext)
            XCTAssertTrue(backToNext.waitForNonExistence(timeout: 5))
        }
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
        start.press(forDuration: 0.55, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.2)
        #endif
    }

    private func addTaskDueToday(_ title: String, in app: XCUIApplication) {
        activate(app.buttons["task-new"].firstMatch)
        let due = app.descendants(matching: .any)["task-due-toggle"].firstMatch
        XCTAssertTrue(due.waitForExistence(timeout: 5))
        #if os(iOS)
        due.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        #else
        activate(due)
        #endif
        selectFixtureDate(in: app)
        let field = app.descendants(matching: .any)["task-detail-title"].firstMatch
        activate(field)
        field.typeText(title)
        activate(app.buttons["task-detail-save"].firstMatch)
    }

    private func selectFixtureDate(in app: XCUIApplication) {
        let picker = app.descendants(matching: .any)["task-due-date"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        #if os(iOS)
        activate(picker)
        let day = app.datePickers.collectionViews.buttons.matching(NSPredicate(
            format: "label MATCHES[c] %@", ".*(?:\\b16\\b.*Dec(?:ember)?|Dec(?:ember)?.*\\b16\\b|12月\\s*16日).*"
        )).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5), app.datePickers.debugDescription)
        day.tap()
        if day.isHittable {
            let toolbar = app.navigationBars.containing(.button, identifier: "task-detail-save").firstMatch
            XCTAssertTrue(toolbar.exists)
            toolbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(day.waitForNonExistence(timeout: 5))
        }
        #else
        app.revealTaskEditorControl(picker)
        picker.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5)).click()
        let calendar = app.dialogs.firstMatch
        let dateInput = calendar.datePickers.element(boundBy: 1)
        let calendarOpened = dateInput.waitForExistence(timeout: 5)
        if !calendarOpened { capture("native-date-picker-did-not-open", in: app) }
        XCTAssertTrue(calendarOpened, app.debugDescription)
        // The lane's native date picker keeps day/month/year order in both app languages.
        dateInput.typeKey(.leftArrow, modifierFlags: [])
        dateInput.typeKey(.leftArrow, modifierFlags: [])
        dateInput.typeKey(.downArrow, modifierFlags: [])
        dateInput.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(calendar.waitForNonExistence(timeout: 5))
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
        XCTAssertTrue(element.waitForExistence(timeout: 5) && element.isHittable, element.debugDescription)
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
    private let unicodeTodayTitle = "今天"
    private let unicodeBackToNextTitle = "回到 Next"
}
#endif
