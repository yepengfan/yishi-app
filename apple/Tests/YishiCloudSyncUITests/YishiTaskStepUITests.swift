import XCTest

@MainActor
extension YishiTaskFirstUITests {
    func testTaskStepsEnglishLight() { runTaskSteps(language: "en", dark: false, complete: false) }
    func testTaskStepsChineseDark() { runTaskSteps(language: "zh-Hans", dark: true, complete: true) }

    #if os(macOS)
    /// The context menu moves and deletes. The editor beside the list follows both.
    func testMovingAndDeletingATaskWithItsEditorOpen() {
        let app = launch(language: "en", dark: false)
        let id = "22222222-2222-2222-2222-222222222222"
        let detail = app.buttons["task-details-\(id)"]
        tap(detail)
        let save = app.buttons["task-detail-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        let due = app.descendants(matching: .any)["task-due-date"].firstMatch
        let today = due.value as? String

        detail.rightClick()
        let move = app.menuItems["calendar.badge.clock"].firstMatch
        XCTAssertTrue(move.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(move.title, "Move to Tomorrow")
        capture("Task context menu", app)
        move.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(app.buttons["task-move-undo"].firstMatch.waitForExistence(timeout: 2))
        capture("Moved to tomorrow", app)
        XCTAssertTrue(detail.waitForNonExistence(timeout: 5), "A task of tomorrow is under Later")
        XCTAssertNotEqual(due.value as? String, today, "The open editor must show the new date")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "Undo must bring the task back to today")
        XCTAssertEqual(due.value as? String, today)

        detail.rightClick()
        let delete = app.menuItems["trash"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5), app.debugDescription)
        delete.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(detail.waitForNonExistence(timeout: 5))
        XCTAssertTrue(save.waitForNonExistence(timeout: 5), "The editor of a deleted task must not stay open")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "Undo must bring the task back")
    }
    #endif

    private func runTaskSteps(language: String, dark: Bool, complete: Bool) {
        let taskTitle = language == "en" ? "Quarterly report" : "季度复盘报告"
        let app = launch(language: language, dark: dark, arguments: ["--demo-task-title=\(taskTitle)"])
        let detail = app.buttons["task-details-\(report)"]
        let timer = app.buttons["task-timer-\(report)"]
        let nextLabel = language == "en" ? "Next step: Draft, 1 of 3 done" : "下一步：Draft，已完成 1 项，共 3 项"
        show(detail, in: app)
        tap(detail)
        writesOnPages("Outline", "Draft", "Proofread")
        editSteps(renames: language == "en", in: app)

        show(detail, in: app)
        let nextStep = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", nextLabel, nextLabel)
        ).firstMatch
        XCTAssertTrue(nextStep.waitForExistence(timeout: 5), detail.debugDescription)
        capture("Task steps row", app)

        tap(timer)
        tap(app.buttons["focus-control-play.fill"])
        respondToPermissionPrompt()
        let pause = app.buttons["focus-control-pause.fill"]
        XCTAssertTrue(pause.exists)
        let current = app.buttons["focus-current-step"]
        XCTAssertTrue(current.label.contains("Draft"))
        if language == "en" {
            tap(current)
            app.buttons["task-step-undo"].pressCompletionUndo()
            XCTAssertTrue(current.label.contains("Draft"))
            XCTAssertTrue(pause.exists)
        }
        capture("Task steps timer", app)
        tap(current)
        XCTAssertTrue(current.label.contains("Proofread"))
        tap(current)

        let confirmation = language == "en" ? "All steps done" : "步骤都做完了"
        let action = if complete {
            language == "en" ? "Complete Task" : "完成任务"
        } else {
            language == "en" ? "Not Now" : "先不"
        }
        let answer = app.buttons[action].firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts[confirmation].exists)
        capture("Task steps completion confirmation", app)
        tap(answer)
        if complete {
            app.buttons["task-completion-undo"].pressCompletionUndo()
        } else {
            XCTAssertTrue(pause.exists)
            XCTAssertTrue(current.waitForNonExistence(timeout: 5))
            collapseTimer(app.buttons["collapse-timer"], in: app)
        }
        show(detail, in: app)
        XCTAssertFalse(nextStep.exists)
    }

    private func editSteps(renames: Bool, in app: XCUIApplication) {
        let add = app.descendants(matching: .any)["task-step-add"].firstMatch
        show(add, in: app)
        tap(add)
        add.typeText("Outline\n")
        add.typeText("Draft\n")
        add.typeText(renames ? "Review\n" : "Proofread\n")

        let rows = app.descendants(matching: .any).matching(identifier: "task-step-open")
        XCTAssertEqual(rows.count, 3)
        if renames { renameStep(rows.element(boundBy: 2), to: "Proofread", in: app) }

        let toggle = app.descendants(matching: .any).matching(identifier: "task-step-toggle").firstMatch
        XCTAssertEqual(toggle.label, "Outline")
        tap(toggle)
        XCTAssertTrue(isChecked(toggle), toggle.debugDescription)
        #if os(iOS)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        // At the top the same swipe pulls the sheet, and a form with changes then asks before it closes.
        if !app.descendants(matching: .any)["task-detail-title"].firstMatch.isHittable {
            app.descendants(matching: .any)["task-detail-form"].firstMatch.swipeDown()
        }
        #endif
        capture("Task steps detail", app)
        tap(app.buttons["task-detail-save"].firstMatch)
    }

    /// Renames a step on its own page, which a tap on the step's row opens.
    private func renameStep(_ row: XCUIElement, to title: String, in app: XCUIApplication) {
        #if os(macOS)
        row.doubleClick()
        #else
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists, row.frame.maxY > keyboard.frame.minY - 64 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.46))
            start.press(
                forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -136)),
                withVelocity: .slow, thenHoldForDuration: 0.15
            )
        }
        row.tap()
        #endif
        let field = app.descendants(matching: .any)["step-detail-title"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        tap(field)
        #if os(macOS)
        field.typeKey("a", modifierFlags: .command)
        #else
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)).doubleTap()
        #endif
        field.typeText("\(title)\n")
        XCTAssertTrue(waitForFieldValue(field, title), String(describing: field.value))
        #if os(macOS)
        app.typeKey("[", modifierFlags: .command)
        #else
        app.navigationBars.buttons.firstMatch.tap()
        #endif
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    }

    private func waitForFieldValue(_ field: XCUIElement, _ value: String) -> Bool {
        let matches = NSPredicate(format: "value == %@", value)
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: matches, object: field)], timeout: 5) == .completed
    }

    private func isChecked(_ toggle: XCUIElement) -> Bool {
        // iOS reports the spoken state and macOS reports a number.
        let checked = NSPredicate { _, _ in ["Checked", "已勾选", "1"].contains(toggle.value.map { "\($0)" } ?? "") }
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: checked, object: nil)], timeout: 3) == .completed
    }
}
