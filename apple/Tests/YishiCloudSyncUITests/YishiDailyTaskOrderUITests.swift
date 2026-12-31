import XCTest

#if DEBUG
@MainActor
final class YishiDailyTaskOrderUITests: XCTestCase {
    func testEnglishLight() { exerciseOrder(language: "en", dark: false) }
    func testChineseDark() { exerciseOrder(language: "zh-Hans", dark: true) }

    #if os(iOS)
    func testHoldLiftsRowAndReordersInPlace() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let overdue = app.buttons["task-details-11111111-1111-1111-1111-111111111111"]
        let dueToday = app.buttons["task-details-22222222-2222-2222-2222-222222222222"]
        let restore = app.buttons["task-restore-automatic-order"]

        assertHero(overdue)
        dueToday.press(forDuration: 1)
        capture("today-hold", in: app)
        XCTAssertFalse(app.buttons["Edit Task"].firstMatch.waitForExistence(timeout: 1),
                       "Holding a Today row should lift it for reordering instead of opening a context menu.")
        XCTAssertFalse(app.buttons["task-detail-save"].firstMatch.exists, "Holding a row should not open the task.")
        XCTAssertFalse(restore.exists)

        for attempt in 1...3 {
            // Release into the open slot above the first task, not onto another row.
            let start = dueToday.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5))
            let slot = overdue.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0))
                .withOffset(CGVector(dx: 0, dy: -6))
            start.press(forDuration: 0.8, thenDragTo: slot, withVelocity: .slow, thenHoldForDuration: 0.5)
            let didReorder = restore.waitForExistence(timeout: 5)
            capture(didReorder ? "today-reordered-in-place-\(attempt)" : "today-reorder-failed-\(attempt)", in: app)
            XCTAssertTrue(didReorder, "Attempt \(attempt): releasing in the slot above the first task should reorder Today.")
            assertHero(dueToday)
            assertRows([dueToday, overdue])
            assertOnlyFirstRowStandsAlone(in: app)
            activate(restore)
            XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
            assertHero(overdue)
            assertOnlyFirstRowStandsAlone(in: app)
        }

        // Taps keep their own actions on a reorderable row.
        let todayID = "22222222-2222-2222-2222-222222222222"
        let editor = app.buttons["task-detail-save"].firstMatch
        activate(dueToday)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        activate(app.buttons["task-detail-cancel"].firstMatch)
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        activate(app.buttons["task-timer-\(todayID)"])
        let start = app.buttons["focus-control-play.fill"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        activate(app.buttons["collapse-timer"])
        XCTAssertTrue(start.waitForNonExistence(timeout: 5))
        XCTAssertFalse(restore.exists, "Taps should not reorder Today.")
        activate(app.buttons["task-complete-\(todayID)"])
        XCTAssertTrue(dueToday.waitForNonExistence(timeout: 5))
    }

    /// A swipe offers a new day and Delete. A full swipe chooses nothing.
    func testSwipeMovesAndDeletesWithUndo() {
        continueAfterFailure = false
        let app = launch(language: "zh-Hans", dark: true)
        let task = app.buttons["task-details-22222222-2222-2222-2222-222222222222"]
        let later = app.buttons["task-details-44444444-4444-4444-4444-444444444444"]
        let delete = app.buttons["删除"].firstMatch

        swipe(task, to: -0.6)
        XCTAssertTrue(delete.waitForExistence(timeout: 3))
        XCTAssertTrue(task.exists, "A full swipe must not delete.")
        // The open row runs out of the window by design.
        attachPage("row-swiped", app, allowing: .cutText)
        activate(app.buttons["改到明天"].firstMatch)
        XCTAssertTrue(task.waitForNonExistence(timeout: 3))
        capture("row-moved", in: app)
        app.buttons["task-move-undo"].firstMatch.pressCompletionUndo()
        XCTAssertTrue(task.waitForExistence(timeout: 3))

        swipe(task, to: 0.3)
        activate(delete)
        XCTAssertTrue(task.waitForNonExistence(timeout: 3))
        capture("row-deleted", in: app)
        app.buttons["task-deletion-undo"].firstMatch.pressCompletionUndo()
        XCTAssertTrue(task.waitForExistence(timeout: 3))

        activate(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "稍后 · ")).firstMatch)
        XCTAssertTrue(later.waitForExistence(timeout: 3))
        swipe(later, to: 0.3)
        XCTAssertTrue(delete.waitForExistence(timeout: 3))
        attachPage("later-row-swiped", app, allowing: .cutText)
        activate(app.buttons["改到今天"].firstMatch)
        XCTAssertTrue(app.buttons["task-move-undo"].firstMatch.waitForExistence(timeout: 2))
        capture("later-row-moved-to-today", in: app)
        // The move keeps 12:00, which has just passed, so the task ranks before the one of 15:00.
        assertRows([later, task])
    }

    private func swipe(_ row: XCUIElement, to end: CGFloat) {
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).press(
            forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: end, dy: 0.5)),
            withVelocity: .default, thenHoldForDuration: 0.1
        )
    }

    func testRunningRowMovesToFirstPlace() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let todayID = "22222222-2222-2222-2222-222222222222"
        let overdue = app.buttons["task-details-11111111-1111-1111-1111-111111111111"]
        let running = app.buttons["task-details-\(todayID)"]
        let restore = app.buttons["task-restore-automatic-order"]

        activate(app.buttons["task-timer-\(todayID)"])
        activate(app.buttons["focus-control-play.fill"])
        activate(app.buttons["collapse-timer"])
        XCTAssertTrue(app.buttons["mini-timer-open"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(running.waitForExistence(timeout: 5))

        // The running row and the mini timer refresh every second. Each hold spans at least one refresh.
        for (attempt, hold) in [2.0, 1.3, 0.6].enumerated() {
            let start = running.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5))
            let slot = overdue.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.2))
            start.press(forDuration: 0.8, thenDragTo: slot, withVelocity: .slow, thenHoldForDuration: hold)
            let didReorder = restore.waitForExistence(timeout: 5)
            capture("today-running-\(didReorder ? "first" : "failed")-\(attempt + 1)", in: app)
            XCTAssertTrue(didReorder, "Attempt \(attempt + 1): the running row should land in first place.")
            assertRows([running, overdue])
            activate(restore)
            XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
            assertRows([overdue, running])
        }
    }

    func testDragStaysInsideToday() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let overdue = app.buttons["task-details-11111111-1111-1111-1111-111111111111"]
        let dueToday = app.buttons["task-details-22222222-2222-2222-2222-222222222222"]
        let undated = app.buttons["task-details-33333333-3333-3333-3333-333333333333"]
        assertRows([overdue, dueToday, undated])

        // Release the first Today row below the undated row.
        let start = overdue.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5))
        let below = undated.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.9))
        start.press(forDuration: 0.8, thenDragTo: below, withVelocity: .slow, thenHoldForDuration: 0.5)
        capture("today-released-below-undated", in: app)
        XCTAssertLessThan(overdue.frame.midY, undated.frame.midY, "A Today row should not leave the Today group.")
        XCTAssertLessThan(dueToday.frame.midY, undated.frame.midY)

        // Rows outside Today keep their context menu and never start a reorder.
        undated.press(forDuration: 1)
        XCTAssertTrue(app.buttons["Edit Task"].firstMatch.waitForExistence(timeout: 5))
        capture("undated-context-menu", in: app)
    }

    /// The first task has a card of its own. The rows after it touch each other, also right after a reorder.
    private func assertOnlyFirstRowStandsAlone(in app: XCUIApplication) {
        let rows = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "task-row-"))
        let gaps = {
            let frames = rows.allElementsBoundByIndex.map(\.frame).sorted { $0.minY < $1.minY }
            return zip(frames, frames.dropFirst()).map { ($1.minY - $0.maxY).rounded() }
        }
        let settled = NSPredicate { _, _ in gaps() == [8, 0] }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: settled, object: nil)], timeout: 5)
        XCTAssertEqual(result, .completed, "Gaps between the rows: \(gaps())")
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
        for control in [dueToday, play, undatedPlay] { control.assertHittable() }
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
        let isFullFlow = language == "en"
        writesOnPages(newTaskTitle)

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

        if isFullFlow {
            drag(dueToday, onto: overdue)
            XCTAssertTrue(restore.waitForExistence(timeout: 5))
            assertHero(dueToday)
        }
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
        source.assertHittable()
        destination.assertHittable()
        let start = source.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5))
        let end = destination.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.25))
        #if os(macOS)
        start.click(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
        #else
        start.press(forDuration: 0.55, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.2)
        #endif
    }

    private func addTaskDueToday(_ title: String, in app: XCUIApplication, language: String) {
        app.openFullNewTaskForm()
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
        let app = XCUIApplication()
        let hero = NSPredicate { _, _ in row.exists && app.firstPlanningRow.identifier == row.identifier }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: hero, object: nil)], timeout: 5), .completed)
    }

    private func assertRows(_ rows: [XCUIElement]) {
        for row in rows { XCTAssertTrue(row.waitForExistence(timeout: 5)) }
        for (above, below) in zip(rows, rows.dropFirst()) {
            XCTAssertLessThan(above.frame.midY, below.frame.midY, "\(above.label) should be above \(below.label)")
        }
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.debugDescription)
        element.assertHittable()
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        attachPage(name, app)
    }

    private let unicodeRestoreTitle = "恢复自动排序"
    private let unicodeTodayTitle = "今天"
}
#endif
