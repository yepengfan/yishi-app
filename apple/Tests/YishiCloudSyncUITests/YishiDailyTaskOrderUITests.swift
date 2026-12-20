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
    #elseif os(macOS)
    func testTodayRowMouseDragAndControls() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let overdueID = "11111111-1111-1111-1111-111111111111"
        let todayID = "22222222-2222-2222-2222-222222222222"
        let undatedID = "33333333-3333-3333-3333-333333333333"
        let overdue = app.buttons["task-details-\(overdueID)"]
        let dueToday = app.buttons["task-details-\(todayID)"]
        let play = app.buttons["task-timer-\(todayID)"]
        let undatedPlay = app.buttons["task-timer-\(undatedID)"]
        let restore = app.buttons["task-restore-automatic-order"]

        assertHero(overdue)
        XCTAssertTrue(dueToday.isHittable && play.isHittable && undatedPlay.isHittable)
        dueToday.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5)).hover()
        capture("today-mouse-hover", in: app)
        let todayPlayEdge = play.frame.maxX
        let undatedPlayEdge = undatedPlay.frame.maxX

        drag(dueToday, onto: overdue)
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        assertHero(dueToday)
        capture("today-mouse-reordered", in: app)
        activate(restore)
        assertHero(overdue)

        let editor = app.buttons["task-detail-save"].firstMatch
        let cancel = app.buttons["task-detail-cancel"].firstMatch
        activate(dueToday)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        // AppKit exposes the inspector footer button without an XCTest hit point.
        cancel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))

        dueToday.rightClick()
        let edit = app.menuItems["pencil"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        cancel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))

        activate(play)
        let start = app.buttons["focus-control-play.fill"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        activate(app.buttons["collapse-timer"])
        XCTAssertTrue(start.waitForNonExistence(timeout: 5))

        activate(app.buttons["task-complete-\(todayID)"])
        XCTAssertTrue(dueToday.waitForNonExistence(timeout: 5))
        XCTAssertEqual(todayPlayEdge, undatedPlayEdge, accuracy: 1, "Today rows should have no extra trailing inset.")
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
        let newTaskTitle = "Review and submit expense receipts"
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

        addTaskDueToday(newTaskTitle, in: app, language: language)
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
        #if os(iOS)
        // Return the scrolled task list to the top before capturing the next day.
        app.swipeDown()
        #endif
        activate(app.buttons["task-test-advance-day"].firstMatch)
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
        assertHero(overdue)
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
        start.press(forDuration: 0.55, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.2)
        #endif
    }

    private func addTaskDueToday(_ title: String, in app: XCUIApplication, language: String) {
        activate(app.buttons["task-new"].firstMatch)
        let due = app.descendants(matching: .any)["task-due-toggle"].firstMatch
        XCTAssertTrue(due.waitForExistence(timeout: 5))
        #if os(iOS)
        due.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        #else
        activate(due)
        #endif
        selectFixtureDate(in: app, language: language)
        let field = app.descendants(matching: .any)["task-detail-title"].firstMatch
        #if os(macOS)
        app.revealTaskEditorControl(field)
        #endif
        activate(field)
        field.typeText(title)
        XCTAssertEqual(field.value as? String, title)
        activate(app.buttons["task-detail-save"].firstMatch)
    }

    private func selectFixtureDate(in app: XCUIApplication, language: String) {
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
        // The left side opens the native calendar. The right side is its stepper.
        picker.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.5)).click()
        let calendar = app.dialogs.firstMatch
        let grid = calendar.datePickers.firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 5), calendar.debugDescription)
        // December 16 is on the third week row. English starts on Monday and Chinese starts on Sunday.
        let wednesday = language == "en" ? 0.37 : 0.49
        grid.coordinate(withNormalizedOffset: CGVector(dx: wednesday, dy: 0.55)).click()
        let dateInput = calendar.datePickers.element(boundBy: 1)
        if dateInput.exists { dateInput.typeKey(.return, modifierFlags: []) }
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

    private let unicodeRestoreTitle = "恢复自动排序"
    private let unicodeTodayTitle = "今天"
}
#endif
