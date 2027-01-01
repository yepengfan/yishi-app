import XCTest

/// Step edits must keep the nested check rules: adding, moving and deleting steps, the titles of new steps,
/// the completion question, and keyboard focus on Mac.
@MainActor
extension YishiTaskFirstUITests {
    /// A step added under a checked step reopens it, and clearing the title of a new step never deletes it.
    func testStepEditsReopenCheckedParentsAndKeepNewSteps() {
        let collect = "Collect project data"
        let appendix = "Draft appendix"
        let app = launch(language: "en", dark: false, arguments: ["--demo-nested-steps"])
        let detail = app.buttons["task-details-\(report)"]
        tap(detail)
        let collectRow = stepRow(collect, in: app)
        XCTAssertTrue(collectRow.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(waitForValue(of: stepToggle(collect, in: app), checked: true))

        openStep(collectRow, titled: collect, in: app)
        addStep("Check the sources", in: app)
        let pageToggle = app.descendants(matching: .any)["step-detail-toggle"].firstMatch
        XCTAssertTrue(waitForValue(of: pageToggle, checked: false), pageToggle.debugDescription)
        goBack(from: collect, in: app)
        XCTAssertTrue(waitForValue(of: stepToggle(collect, in: app), checked: false))
        XCTAssertTrue(waitForLabel(of: stepRow(collect, in: app), containing: "0 of 1 done"))

        addStep(appendix, in: app)
        openStep(stepRow(appendix, in: app), titled: appendix, in: app)
        addStep("Figure list", in: app)
        clearStepTitle(in: app)
        goBack(from: appendix, in: app)
        let appendixRow = stepRow(appendix, in: app)
        XCTAssertTrue(appendixRow.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(appendixRow.label.contains("0 of 1 done"), appendixRow.label)
        tap(app.buttons["task-detail-save"].firstMatch)
        XCTAssertTrue(app.buttons["task-detail-save"].firstMatch.waitForNonExistence(timeout: 5))
        show(detail, in: app)
        activateSettledRow(detail, in: app.taskPlanningList)
        XCTAssertTrue(stepRow(appendix, in: app).waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(stepRow(appendix, in: app).label.contains("0 of 1 done"))

        #if os(macOS)
        // Tab moves an open step under the checked step above it, which reopens that step.
        tap(stepToggle(collect, in: app))
        XCTAssertTrue(waitForValue(of: stepToggle(collect, in: app), checked: true))
        stepRow("Draw three trend charts", in: app).click()
        app.typeKey(.tab, modifierFlags: [])
        XCTAssertTrue(stepRow("Draw three trend charts", in: app).waitForNonExistence(timeout: 3), app.debugDescription)
        XCTAssertTrue(waitForValue(of: stepToggle(collect, in: app), checked: false))
        #endif
        tap(app.buttons["task-detail-cancel"].firstMatch)
    }

    /// Checking every step of a task without a title cannot complete it, and typing the title later must not ask.
    func testCheckingEveryStepOfAnUntitledTaskNeverAsksLater() {
        let text = NestedStepText("en")
        let app = launch(language: "en", dark: false, arguments: ["--demo-nested-steps"])
        app.openFullNewTaskForm()
        addStep("Book the venue", in: app)
        let toggle = stepToggle("Book the venue", in: app)
        tap(toggle)
        XCTAssertTrue(waitForValue(of: toggle, checked: true), toggle.debugDescription)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        tap(title)
        title.typeText("Plan the offsite")
        XCTAssertFalse(app.staticTexts[text.allDone].firstMatch.waitForExistence(timeout: 3), app.debugDescription)
        XCTAssertEqual(title.value as? String, "Plan the offsite")
        tap(app.buttons["task-detail-cancel"].firstMatch)
    }

    /// Deleting the last open child checks its parent, and deleting the last open top-level step asks to complete.
    func testDeletingTheLastOpenStepChecksItsParentAndAsksToComplete() {
        let text = NestedStepText("en")
        let app = launch(language: "en", dark: false, arguments: ["--demo-nested-steps"])
        tap(app.buttons["task-details-\(report)"])
        openStepAfterWaitingForRow(text.charts, in: app)
        tap(stepToggle(text.defect, in: app))
        XCTAssertTrue(waitForValue(of: stepToggle(text.defect, in: app), checked: true))
        let pageToggle = app.descendants(matching: .any)["step-detail-toggle"].firstMatch
        XCTAssertTrue(waitForValue(of: pageToggle, checked: false), pageToggle.debugDescription)
        deleteStep(text.plan, in: app)
        XCTAssertTrue(waitForValue(of: pageToggle, checked: true), pageToggle.debugDescription)
        goBack(from: text.charts, in: app)
        XCTAssertTrue(waitForValue(of: stepToggle(text.charts, in: app), checked: true))

        for title in [text.problems, text.send] {
            let toggle = stepToggle(title, in: app)
            show(toggle, in: app)
            tap(toggle)
            XCTAssertTrue(waitForValue(of: toggle, checked: true), toggle.debugDescription)
        }
        XCTAssertFalse(app.staticTexts[text.allDone].firstMatch.exists)
        deleteStep(text.friday, in: app)
        XCTAssertTrue(app.staticTexts[text.allDone].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        tap(app.buttons[text.notNow].firstMatch)
        XCTAssertTrue(app.staticTexts[text.allDone].firstMatch.waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["task-detail-save"].firstMatch.exists, app.debugDescription)
        tap(app.buttons["task-detail-cancel"].firstMatch)
    }

    private func openStepAfterWaitingForRow(_ title: String, in app: XCUIApplication) {
        let row = stepRow(title, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        openStep(row, titled: title, in: app)
    }

    /// Swipe to delete on iPhone; the Delete key on the selected row on Mac.
    private func deleteStep(_ title: String, in app: XCUIApplication) {
        let row = stepRow(title, in: app)
        show(row, in: app)
        #if os(macOS)
        scrollAboveActionBar(row, in: app)
        row.click()
        app.typeKey(.delete, modifierFlags: [])
        #else
        row.swipeLeft()
        tap(app.buttons["Delete"].firstMatch)
        #endif
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), app.debugDescription)
    }

    private func addStep(_ title: String, in app: XCUIApplication) {
        let add = app.descendants(matching: .any)["task-step-add"].firstMatch
        show(add, in: app)
        #if os(macOS)
        scrollAboveActionBar(add, in: app)
        #endif
        tap(add)
        add.typeText("\(title)\n")
        XCTAssertTrue(stepRow(title, in: app).waitForExistence(timeout: 5), app.debugDescription)
    }

    #if os(macOS)
    /// The form scrolls below the buttons of the editor. A control there has a position, but a click lands on the bar.
    private func scrollAboveActionBar(_ element: XCUIElement, in app: XCUIApplication) {
        let bar = app.buttons["task-detail-save"].firstMatch
        let form = app.scrollViews.containing(.textField, identifier: "task-step-add").firstMatch
        for _ in 0..<8 where element.frame.maxY > bar.frame.minY - 12 { form.scroll(byDeltaX: 0, deltaY: -60) }
        XCTAssertLessThanOrEqual(element.frame.maxY, bar.frame.minY - 12, "\(element)")
    }
    #endif

    private func clearStepTitle(in app: XCUIApplication) {
        let field = app.descendants(matching: .any)["step-detail-title"].firstMatch
        let length = (field.value as? String)?.count ?? 0
        #if os(macOS)
        tap(field)
        field.typeKey("a", modifierFlags: .command)
        field.typeKey(.delete, modifierFlags: [])
        #else
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: length + 2))
        #endif
        XCTAssertEqual((field.value as? String) ?? "", "", field.debugDescription)
    }

    private func waitForValue(of toggle: XCUIElement, checked: Bool) -> Bool {
        let values = checked ? ["Checked", "1"] : ["Unchecked", "0"]
        let matches = NSPredicate { _, _ in toggle.exists && values.contains(toggle.value.map { "\($0)" } ?? "") }
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: matches, object: nil)], timeout: 5) == .completed
    }

    #if os(macOS)
    /// Moving a step drops the undo of an earlier check, so undoing can never leave a parent checked over an open step.
    func testMacMovingACheckedStepDropsItsUndo() {
        let text = NestedStepText("en")
        let collect = "Collect project data"
        let app = launch(language: "en", dark: false, arguments: ["--demo-nested-steps"])
        tap(app.buttons["task-details-\(report)"])
        let collectToggle = stepToggle(collect, in: app)
        XCTAssertTrue(collectToggle.waitForExistence(timeout: 5), app.debugDescription)
        tap(collectToggle)
        XCTAssertTrue(waitForValue(of: collectToggle, checked: false), collectToggle.debugDescription)
        tap(stepToggle(text.charts, in: app))
        let undo = app.buttons["task-step-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 2), app.debugDescription)

        stepRow(text.charts, in: app).click()
        app.typeKey(.tab, modifierFlags: [])
        XCTAssertTrue(stepRow(text.charts, in: app).waitForNonExistence(timeout: 3), app.debugDescription)
        let staleUndo = undo.exists
        XCTAssertFalse(staleUndo, "The undo of the check stayed after the step moved")
        if staleUndo { undo.pressCompletionUndo() }
        XCTAssertTrue(waitForValue(of: collectToggle, checked: true), collectToggle.debugDescription)
        XCTAssertTrue(waitForLabel(of: stepRow(collect, in: app), containing: text.progress(done: 1, total: 1)))
        tap(app.buttons["task-detail-cancel"].firstMatch)
    }

    /// Tab and Shift-Tab fall through to the next control when the step cannot move a level.
    func testMacTabLeavesAStepThatCannotMove() {
        let text = NestedStepText("en")
        let collect = "Collect project data"
        let app = launch(language: "en", dark: false, arguments: ["--demo-nested-steps"])
        tap(app.buttons["task-details-\(report)"])
        let first = stepRow(collect, in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 5), app.debugDescription)
        first.click()
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        // Return opens the step that has the focus.
        XCTAssertTrue(waitForStepPage(titled: text.charts, in: app), "Tab kept the focus on the first step")
        goBack(from: text.charts, in: app)

        let charts = stepRow(text.charts, in: app)
        XCTAssertTrue(charts.waitForExistence(timeout: 5), app.debugDescription)
        charts.click()
        app.typeKey(.tab, modifierFlags: .shift)
        XCTAssertTrue(stepRow(text.charts, in: app).exists, app.debugDescription)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(waitForStepPage(titled: collect, in: app), "Shift-Tab kept the focus on a top-level step")
    }
    #endif
}
