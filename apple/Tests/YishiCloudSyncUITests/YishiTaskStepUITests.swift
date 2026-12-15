import XCTest

@MainActor
extension YishiTaskFirstUITests {
    func testTaskStepsEnglishLight() { runTaskSteps(language: "en", dark: false, complete: false) }
    func testTaskStepsEnglishDark() { runTaskSteps(language: "en", dark: true, complete: true) }
    func testTaskStepsChineseLight() { runTaskSteps(language: "zh-Hans", dark: false, complete: true) }
    func testTaskStepsChineseDark() { runTaskSteps(language: "zh-Hans", dark: true, complete: false) }

    private func runTaskSteps(language: String, dark: Bool, complete: Bool) {
        let app = launch(language: language, dark: dark)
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
        let pause = app.buttons["focus-control-pause.fill"]
        XCTAssertTrue(pause.exists)
        let current = app.buttons["focus-current-step"]
        XCTAssertTrue(current.label.contains("Draft"))
        capture("Task steps timer", app)
        tap(current)
        let undo = app.buttons["task-step-undo"]
        tap(undo)
        XCTAssertTrue(current.label.contains("Draft"))
        XCTAssertTrue(pause.exists)
        tap(current)
        XCTAssertTrue(current.label.contains("proof"))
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
            tap(app.buttons["task-completion-undo"])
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
        tap(review)
        review.typeText(" proof\n")

        let toggle = app.descendants(matching: .any).matching(identifier: "task-step-toggle").firstMatch
        tap(toggle)
        #if os(iOS)
        if app.keyboards.firstMatch.exists {
            let header = app.staticTexts.matching(NSPredicate(format: "label == %@ OR label == %@", "Steps", "步骤")).firstMatch
            if header.isHittable { activate(header) }
        }
        #endif
        capture("Task steps detail", app)
        tap(app.buttons["task-detail-save"].firstMatch)
    }
}
