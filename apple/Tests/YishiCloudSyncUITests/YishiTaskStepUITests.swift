import XCTest

@MainActor
extension YishiTaskFirstUITests {
    func testTaskStepsEnglishLight() { runTaskSteps(language: "en", dark: false, complete: false) }
    func testTaskStepsEnglishDark() { runTaskSteps(language: "en", dark: true, complete: true) }
    func testTaskStepsChineseLight() { runTaskSteps(language: "zh-Hans", dark: false, complete: true) }
    func testTaskStepsChineseDark() { runTaskSteps(language: "zh-Hans", dark: true, complete: false) }

    #if os(macOS)
    func testSavingAfterTaskDeletionClosesEditor() {
        let app = launch(language: "en", dark: false)
        let id = "22222222-2222-2222-2222-222222222222"
        let detail = app.buttons["task-details-\(id)"]
        tap(detail)
        let save = app.buttons["task-detail-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))

        detail.rightClick()
        let delete = app.menuItems["trash"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5), app.debugDescription)
        delete.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(detail.waitForNonExistence(timeout: 5))
        tap(save)
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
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
        editSteps(in: app)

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
        tap(current)
        app.buttons["task-step-undo"].pressCompletionUndo()
        XCTAssertTrue(current.label.contains("Draft"))
        XCTAssertTrue(pause.exists)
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

    private func editSteps(in app: XCUIApplication) {
        let add = app.descendants(matching: .any)["task-step-add"].firstMatch
        show(add, in: app)
        tap(add)
        add.typeText("Outline\n")
        add.typeText("Draft\n")
        add.typeText("Review\n")

        let fields = app.descendants(matching: .any).matching(identifier: "task-step-title")
        XCTAssertEqual(fields.count, 3)
        let review = fields.element(boundBy: 2)
        #if os(macOS)
        tap(review)
        review.typeKey("a", modifierFlags: .command)
        #else
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists, review.frame.maxY > keyboard.frame.minY - 64 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.46))
            start.press(
                forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -136)),
                withVelocity: .slow, thenHoldForDuration: 0.15
            )
        }
        tap(review)
        review.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)).doubleTap()
        #endif
        review.typeText("Proofread\n")

        let toggle = app.descendants(matching: .any).matching(identifier: "task-step-toggle").firstMatch
        tap(toggle)
        let checked = app.buttons["task-step-completed-title"].firstMatch
        XCTAssertTrue(checked.waitForExistence(timeout: 3))
        XCTAssertEqual(checked.label, "Outline")
        #if os(iOS)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        app.descendants(matching: .any)["task-detail-form"].firstMatch.swipeDown()
        #endif
        capture("Task steps detail", app)
        tap(app.buttons["task-detail-save"].firstMatch)
    }
}
