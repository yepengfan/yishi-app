import XCTest

#if DEBUG
@MainActor
extension XCUIApplication {
    /// Presses the system back button of the Completed page.
    func goBackFromCompletedTasks() {
        #if os(macOS)
        let back = mainTestWindow.toolbars.buttons["completed-back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), debugDescription)
        back.click()
        #else
        let back = navigationBars.buttons["BackButton"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), debugDescription)
        back.tap()
        #endif
    }
}

@MainActor
final class YishiCompletedPageUITests: XCTestCase {
    /// The demo clock stands at noon on December 16, 2026.
    private let newest = "C0000000-0000-4000-8000-000000000000"
    private let second = "C0000000-0000-4000-8000-000000000001"
    private let café = "C0000000-0000-4000-8000-000000000006"
    private let future = "22222222-2222-2222-2222-222222222222"

    func testFlowEnglishLight() {
        let app = launch(language: "en", dark: false)
        let link = app.buttons["tasks-completed"].firstMatch
        let later = later(in: app)
        activate(later, at: laterTitle)
        reach(link, in: app)
        let place = link.frame
        attachPage("en-light tasks", app)
        activate(link)

        // The page opens at the top, the newest task first.
        let row = app.buttons["completed-details-\(newest)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let top = row.frame
        XCTAssertLessThan(top.minY, app.buttons["completed-details-\(second)"].firstMatch.frame.minY)
        assertDay("Today", in: app)
        assertDay("Yesterday", in: app)
        attachPage("en-light completed", app)

        search("CAFE", in: app)
        let found = app.buttons["completed-details-\(café)"].firstMatch
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertTrue(found.exists)
        attachPage("en-light search", app)
        endSearch(in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        restoreAndDelete(row, in: app)
        openDetail(of: row, in: app)
        XCTAssertEqual(row.frame.minY, top.minY, accuracy: 1)

        #if os(macOS)
        // Without changes the detail beside the page does not hold Back up.
        activate(row)
        let form = app.descendants(matching: .any)["task-detail-form"].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        app.goBackFromCompletedTasks()
        XCTAssertTrue(form.waitForNonExistence(timeout: 5))
        #else
        app.goBackFromCompletedTasks()
        #endif
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertEqual(link.frame.minY, place.minY, accuracy: 1, "Tasks must stay where it was.")
        XCTAssertTrue(app.buttons["task-details-\(future)"].firstMatch.exists, "Later must stay open.")
        openFromSchedule(in: app, link: link)
        #if os(iOS)
        reach(link, in: app)
        activate(link)
        activate(row)
        let sheet = app.descendants(matching: .any)["task-detail-form"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        openLink("yishi://tasks", in: app)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "A link to Tasks left the detail open.")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "A link to Tasks left the Completed page open.")
        app.buttons["task-new"].firstMatch.assertHittable()
        #endif
    }

    #if os(iOS)
    private func openLink(_ link: String, in app: XCUIApplication) {
        guard let url = URL(string: link) else { return XCTFail(link) }
        XCUIDevice.shared.system.open(url)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 8))
    }
    #endif

    func testPagesChineseDark() {
        let app = launch(language: "zh-Hans", dark: true)
        let link = app.buttons["tasks-completed"].firstMatch
        reach(link, in: app)
        XCTAssertEqual(link.label, "已完成")
        attachPage("zh-dark tasks", app)
        activate(link)
        let row = app.buttons["completed-details-\(newest)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        assertDay("12月14日 周一", in: app)
        attachPage("zh-dark completed", app)
        activate(app.buttons["task-restore-\(second)"].firstMatch)
        XCTAssertTrue(app.buttons["task-restore-undo"].firstMatch.waitForExistence(timeout: 2))
        attachPage("zh-dark restored", app)
        search("发票", in: app)
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        writesOnPages("发票")
        attachPage("zh-dark nothing found", app)
    }

    #if os(macOS)
    /// Opening the page closes the detail beside Tasks. The Tasks row in the sidebar, Command-2 and Command-N lead back,
    /// and close the detail beside the page.
    func testWaysToAndFromThePageOnMac() {
        let app = launch(language: "en", dark: false)
        let link = app.buttons["tasks-completed"].firstMatch
        let row = app.buttons["completed-details-\(newest)"].firstMatch
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        activate(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'task-details-'")).firstMatch)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        activate(link)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "The detail belongs to Tasks.")

        app.taskSidebarRow.click()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertFalse(title.exists)
        let detail = app.descendants(matching: .any)["task-detail-form"].firstMatch
        activate(link)
        activate(row)
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertTrue(detail.waitForNonExistence(timeout: 5), "Command-2 left the detail of the completed task open.")

        activate(link)
        activate(row)
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(detail.waitForNonExistence(timeout: 5), "Command-N left the detail of the completed task open.")
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        app.typeText("Call the bank\r")
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        let added = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'task-details-' AND label CONTAINS 'Call the bank'"
        )).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 5))
        added.assertHittable()
    }
    #endif

    #if os(macOS)
    /// No way back may lose what was typed in the detail beside the page.
    func testLeavingChangesBesideThePageOnMac() {
        let app = launch(language: "en", dark: false, windowWidth: 1250)
        let link = app.buttons["tasks-completed"].firstMatch
        let row = app.buttons["completed-details-\(newest)"].firstMatch
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        activate(link)
        addToTitle(" draft", of: row, in: app)

        app.goBackFromCompletedTasks()
        attachPage("en-light leaving changes", app)
        keepEditing(title, beside: row, in: app)
        app.taskSidebarRow.click()
        keepEditing(title, beside: row, in: app)

        app.goBackFromCompletedTasks()
        answer("Discard Changes", in: app)
        activate(link)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertFalse(row.label.contains("draft"), row.label)
        addToTitle(" draft", of: row, in: app)
        app.goBackFromCompletedTasks()
        answer("Save", in: app)
        activate(link)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("draft"), row.label)
    }

    private func addToTitle(_ text: String, of row: XCUIElement, in app: XCUIApplication) {
        activate(row)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        activate(title)
        app.typeKey(.rightArrow, modifierFlags: .command)
        app.typeText(text)
        XCTAssertTrue((title.value as? String)?.contains(text) == true)
    }

    private func keepEditing(_ title: XCUIElement, beside row: XCUIElement, in app: XCUIApplication) {
        answer("Keep Editing", in: app)
        XCTAssertTrue(row.exists)
        XCTAssertTrue((title.value as? String)?.contains("draft") == true)
    }

    /// A Mac alert has no identifiers on its buttons.
    private func answer(_ label: String, in app: XCUIApplication) {
        let question = app.staticTexts["Save your changes?"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        activate(app.sheets.buttons[label].firstMatch)
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
    }
    #endif

    /// Both actions can be undone, and the row comes back to its place.
    private func restoreAndDelete(_ row: XCUIElement, in app: XCUIApplication) {
        let place = row.frame
        activate(app.buttons["task-restore-\(newest)"].firstMatch)
        XCTAssertTrue(row.waitForNonExistence(timeout: 2))
        let restored = app.buttons["task-restore-undo"].firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 2))
        attachPage("en-light restored", app)
        restored.pressCompletionUndo()
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        #if os(macOS)
        row.rightClick()
        // The Edit menu has a Delete of its own, so this goes by the picture.
        let delete = app.menuItems["trash"].firstMatch
        XCTAssertTrue(app.menuItems["Restore to active"].firstMatch.waitForExistence(timeout: 5))
        #else
        row.press(forDuration: 1)
        let delete = app.buttons["Delete"].firstMatch
        XCTAssertTrue(app.buttons["Restore to active"].firstMatch.waitForExistence(timeout: 5))
        #endif
        activate(delete)
        XCTAssertTrue(row.waitForNonExistence(timeout: 2))
        app.buttons["task-deletion-undo"].firstMatch.pressCompletionUndo()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.frame.minY, place.minY, accuracy: 1)
    }

    private func openDetail(of row: XCUIElement, in app: XCUIApplication) {
        activate(row)
        XCTAssertTrue(app.descendants(matching: .any)["task-detail-form"].firstMatch.waitForExistence(timeout: 5))
        attachPage("en-light detail", app)
        closeDetail(in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    /// A completed task from Schedule shows only its detail, over Tasks.
    private func openFromSchedule(in app: XCUIApplication, link: XCUIElement) {
        #if os(macOS)
        app.mainTestWindow.descendants(matching: .any)["sidebar-schedule"].firstMatch.click()
        #else
        app.tabBars.buttons["Schedule"].firstMatch.tap()
        #endif
        let block = app.buttons["schedule-focus-completed"].firstMatch
        activate(block)
        activate(app.buttons["schedule-open-task"].firstMatch)
        XCTAssertTrue(app.descendants(matching: .any)["task-detail-form"].firstMatch.waitForExistence(timeout: 5))
        attachPage("en-light detail from Schedule", app)
        closeDetail(in: app)
        XCTAssertTrue(app.buttons["task-new"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["completed-details-\(newest)"].firstMatch.exists)
    }

    /// A Mac has the text of a heading as its value.
    private func assertDay(_ title: String, in app: XCUIApplication) {
        let named = NSPredicate(format: "label == %@ OR value == %@", title, title)
        let page = app.descendants(matching: .any)["completed-tasks-scroll"].firstMatch
        XCTAssertTrue(page.descendants(matching: .any).matching(named).firstMatch.exists, title)
    }

    private func closeDetail(in app: XCUIApplication) {
        let cancel = app.buttons["task-detail-cancel"].firstMatch
        activate(cancel)
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5))
    }

    private func search(_ text: String, in app: XCUIApplication) {
        let field = app.searchFields.firstMatch
        activate(field)
        field.typeText(text)
    }

    private func endSearch(in app: XCUIApplication) {
        #if os(macOS)
        app.typeKey(.escape, modifierFlags: [])
        #else
        let close = app.navigationBars.buttons["Close"].firstMatch
        activate(close.exists ? close : app.navigationBars.buttons["Cancel"].firstMatch)
        #endif
    }

    private func later(in app: XCUIApplication) -> XCUIElement {
        let label = NSPredicate(format: "label BEGINSWITH %@", "Later · ")
        #if os(macOS)
        return app.disclosureTriangles.matching(label).firstMatch
        #else
        return app.buttons.matching(label).firstMatch
        #endif
    }

    #if os(macOS)
    private let laterTitle = CGVector(dx: 26, dy: 6)
    #else
    private let laterTitle = CGVector(dx: 20, dy: 16)
    #endif

    private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        let list = app.taskPlanningList
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        for _ in 0..<5 {
            #if os(macOS)
            list.scroll(byDeltaX: 0, deltaY: -300)
            #else
            list.swipeUp()
            #endif
        }
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        element.assertHittable()
    }

    private func launch(language: String, dark: Bool, windowWidth: Int? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-later", "--demo-later-reset", "--demo-later-long-list", "--demo-completed=40",
            dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ]
        #if os(macOS)
        // The Chinese check also covers the narrowest window.
        if let width = windowWidth ?? (dark ? 780 : nil) { app.launchArguments.append("--mac-ui-test-window-width=\(width)") }
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
    }

    private func activate(_ element: XCUIElement, at offset: CGVector? = nil) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing \(element)")
        let target = offset.map { element.coordinate(withNormalizedOffset: .zero).withOffset($0) }
        #if os(macOS)
        if let target { target.click() } else { element.click() }
        #else
        if let target { target.tap() } else { element.tap() }
        #endif
    }
}
#endif
