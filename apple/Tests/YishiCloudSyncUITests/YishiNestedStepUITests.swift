import XCTest

/// Strings and step titles of the `--demo-nested-steps` fixture in each test language.
private struct NestedStepText {
    let english: Bool

    init(_ language: String) { english = language == "en" }

    var charts: String { english ? "Draw three trend charts" : "画三张趋势图" }
    var defect: String { english ? "Defect rate" : "缺陷率" }
    var plan: String { english ? "Plan completion rate" : "计划完成率" }
    var planNotes: String { english ? "Count only the Q1 and Q2 commitments" : "只算 Q1 和 Q2 的承诺项" }
    var problems: String { english ? "Write problems and improvements" : "写问题与改进" }
    var send: String { english ? "Send to the team to read ahead" : "发给团队预读" }
    var friday: String { english ? "Go through it at Friday's meeting" : "周五会上过一遍" }
    var chapterFive: String { english ? "Chapter 5 Replication" : "第 5 章 复制" }
    var sectionTwo: String { english ? "5.2 Problems with replication lag" : "5.2 复制延迟问题" }
    var sectionThree: String { english ? "5.3 Multi-leader replication" : "5.3 多领导者复制" }
    var sectionTwoNotes: String {
        english ? "Read your own writes, monotonic reads, consistent prefix reads: one example each"
            : "读自己的写、单调读、一致前缀读，各举一个例子"
    }
    var allDone: String { english ? "All steps done" : "步骤都做完了" }
    var notNow: String { english ? "Not Now" : "先不" }
    var completeTask: String { english ? "Complete Task" : "完成任务" }
    var completeItem: String { english ? "Complete Item" : "完成条目" }

    func next(_ step: String, done: Int, total: Int) -> String {
        english ? "Next step: \(step), \(done) of \(total) done" : "下一步：\(step)，\(progress(done: done, total: total))"
    }

    func progress(done: Int, total: Int) -> String {
        english ? "\(done) of \(total) done" : "已完成 \(done) 项，共 \(total) 项"
    }

    func autoChecked(_ step: String, parent: String) -> String {
        english ? "Checked “\(step)”; “\(parent)” is done too" : "已勾选「\(step)」，「\(parent)」也勾上了"
    }

    func checkedWithSteps(_ step: String) -> String {
        english ? "Checked “\(step)” and its steps" : "已勾选「\(step)」和下一层步骤"
    }
}

@MainActor
extension YishiTaskFirstUITests {
    private var readingHead: String { "B1000002-0000-0000-0000-000000000002" }

    func testNestedTaskStepsEnglishLight() { runNestedTaskSteps(language: "en", dark: false, complete: true) }
    func testNestedTaskStepsEnglishDark() { runNestedTaskSteps(language: "en", dark: true, complete: false) }
    func testNestedTaskStepsChineseLight() { runNestedTaskSteps(language: "zh-Hans", dark: false, complete: false) }
    func testNestedTaskStepsChineseDark() { runNestedTaskSteps(language: "zh-Hans", dark: true, complete: true) }

    func testQueueItemStepsEnglishLight() { runQueueItemSteps(language: "en", dark: false) }
    func testQueueItemStepsEnglishDark() { runQueueItemSteps(language: "en", dark: true) }
    func testQueueItemStepsChineseLight() { runQueueItemSteps(language: "zh-Hans", dark: false) }
    func testQueueItemStepsChineseDark() { runQueueItemSteps(language: "zh-Hans", dark: true) }

    private func runNestedTaskSteps(language: String, dark: Bool, complete: Bool) {
        let text = NestedStepText(language)
        let app = launch(language: language, dark: dark, arguments: ["--demo-nested-steps", "--demo-morning"])
        let detail = app.buttons["task-details-\(report)"]
        show(detail, in: app)
        let rowValue = String(describing: detail.value)
        XCTAssertTrue(rowValue.contains(text.next(text.defect, done: 1, total: 5)), detail.debugDescription)
        capture("Nested steps 01 Tasks row", app)
        let suggested = labeled(text.next(text.sectionTwo, done: 4, total: 12), in: app)
        #if os(macOS)
        let list = app.taskPlanningList
        list.scroll(byDeltaX: 0, deltaY: -400)
        #endif
        show(suggested, in: app)
        capture("Nested steps 02 Suggested queue item", app)

        #if os(macOS)
        list.scroll(byDeltaX: 0, deltaY: 400)
        #else
        // Drag inside the list because the radar above it is pinned.
        for _ in 0..<6 where !(detail.exists && detail.isHittable) {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 280)))
        }
        #endif
        show(detail, in: app)
        tap(detail)
        let charts = stepRow(text.charts, in: app)
        XCTAssertTrue(charts.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(charts.label.contains(text.progress(done: 1, total: 3)), charts.label)
        let problems = stepRow(text.problems, in: app)
        XCTAssertTrue(problems.label.contains(text.english ? "List the three" : "先列三条"), problems.label)
        capture("Nested steps 03 Task detail", app)

        openStep(charts, titled: text.charts, in: app)
        capture("Nested steps 04 Step detail", app)
        openStep(stepRow(text.plan, in: app), titled: text.plan, in: app)
        writeNotesAndChildStep(in: app)
        capture("Nested steps 05 Notes and a child step", app)
        goBack(from: text.plan, in: app)
        let plan = stepRow(text.plan, in: app)
        XCTAssertTrue(plan.waitForExistence(timeout: 5))
        XCTAssertTrue(plan.label.contains("\(text.planNotes) Q1-Q2"), plan.label)
        XCTAssertTrue(plan.label.contains(text.progress(done: 0, total: 1)), plan.label)
        capture("Nested steps 06 Step row with notes and child steps", app)
        goBack(from: text.charts, in: app)
        tap(app.buttons["task-detail-save"].firstMatch)

        checkFromTimer(text: text, complete: complete, in: app)
    }

    private func writeNotesAndChildStep(in app: XCUIApplication) {
        let notes = app.descendants(matching: .any)["step-detail-notes"].firstMatch
        #if os(macOS)
        tap(notes)
        notes.typeKey(.downArrow, modifierFlags: .command)
        #else
        // A tap after the last character puts the cursor at the end.
        notes.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.95)).tap()
        #endif
        notes.typeText(" Q1-Q2")
        let add = app.descendants(matching: .any)["task-step-add"].firstMatch
        tap(add)
        add.typeText("Q3\n")
        XCTAssertTrue(stepRow("Q3", in: app).waitForExistence(timeout: 5), app.debugDescription)
    }

    /// The undo message must not cover the pause and stop buttons, even in the smallest Mac window.
    private func assertUndoClearsTimerButtons(in app: XCUIApplication) {
        let undo = app.buttons["task-step-undo"].frame
        let pause = app.buttons["focus-control-pause.fill"].frame
        // The message pads its Undo button by 8 points.
        XCTAssertLessThanOrEqual(pause.maxY, undo.minY - 8, "pause \(pause), undo \(undo)")
    }

    private func checkFromTimer(text: NestedStepText, complete: Bool, in app: XCUIApplication) {
        activateSettledRow(app.buttons["task-timer-\(report)"], in: app.taskPlanningList)
        tap(app.buttons["focus-control-play.fill"])
        respondToPermissionPrompt()
        let current = app.buttons["focus-current-step"]
        XCTAssertTrue(current.waitForExistence(timeout: 5))
        XCTAssertTrue(current.label.contains(text.charts) && current.label.contains(text.defect), current.label)
        capture("Nested steps 07 Timer current step with its path", app)
        tap(current)
        XCTAssertTrue(waitForLabel(of: current, containing: "Q3"), current.label)
        XCTAssertTrue(current.label.contains(text.plan), current.label)
        capture("Nested steps 08 Timer two-level path", app)

        // Undo first: the toast lasts 3.5 seconds, less than the checks and screenshot below can take.
        tap(current)
        app.buttons["task-step-undo"].pressCompletionUndo()
        XCTAssertTrue(waitForLabel(of: current, containing: "Q3"), current.label)

        tap(current)
        let toast = app.staticTexts[text.autoChecked("Q3", parent: text.charts)]
        XCTAssertTrue(toast.waitForExistence(timeout: 3), app.debugDescription)
        assertUndoClearsTimerButtons(in: app)
        capture("Nested steps 09 Parent checked automatically", app)

        for title in [text.problems, text.send] {
            XCTAssertTrue(waitForLabel(of: current, containing: title), current.label)
            tap(current)
        }
        XCTAssertTrue(waitForLabel(of: current, containing: text.friday), current.label)
        checkRunningRow(text: text, in: app)
        tap(current)
        let answer = app.buttons[complete ? text.completeTask : text.notNow].firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts[text.allDone].exists)
        capture("Nested steps 10 Last step confirmation", app)
        tap(answer)
        if complete {
            app.buttons["task-completion-undo"].pressCompletionUndo()
        } else {
            XCTAssertTrue(current.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["focus-control-pause.fill"].exists)
            collapseTimer(app.buttons["collapse-timer"], in: app)
        }
    }

    /// The running task's list row refreshes every second and must still show the step and open its details.
    private func checkRunningRow(text: NestedStepText, in app: XCUIApplication) {
        collapseTimer(app.buttons["collapse-timer"], in: app)
        let detail = app.buttons["task-details-\(report)"]
        show(detail, in: app)
        XCTAssertTrue(
            String(describing: detail.value).contains(text.next(text.friday, done: 4, total: 5)), detail.debugDescription
        )
        capture("Nested steps 11 Running row with the next step", app)
        tap(detail)
        let friday = stepRow(text.friday, in: app)
        XCTAssertTrue(friday.waitForExistence(timeout: 5), app.debugDescription)
        tap(app.buttons["task-detail-cancel"].firstMatch)
        XCTAssertTrue(friday.waitForNonExistence(timeout: 5))
        // iPhone reopens a running timer from the bar above the tab bar; the Mac row keeps its timer button.
        #if os(iOS)
        tap(app.buttons["mini-timer-open"].firstMatch)
        #else
        activateSettledRow(app.buttons["task-timer-\(report)"], in: app.taskPlanningList)
        #endif
        XCTAssertTrue(app.buttons["focus-current-step"].waitForExistence(timeout: 5), app.debugDescription)
    }

    /// Mac rows move while the inspector opens or closes, so click only once the row rests inside its list.
    private func activateSettledRow(_ element: XCUIElement, in list: XCUIElement) {
        #if os(macOS)
        _ = settledRowFrame(element, in: list)
        #endif
        activate(element)
    }

    private func queueOverview(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["queue-overview"].firstMatch
    }

    #if os(macOS)
    private func settledRowFrame(_ element: XCUIElement, in list: XCUIElement) -> CGRect {
        let deadline = Date().addingTimeInterval(8)
        var frame = element.frame
        var unchanged = 0
        while unchanged < 4, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            let next = element.frame
            unchanged = next == frame && list.frame.contains(next) ? unchanged + 1 : 0
            frame = next
        }
        XCTAssertEqual(unchanged, 4, "The row never came to rest inside the list: \(frame) in \(list.frame)")
        XCTAssertTrue(element.isHittable, "Something covers the row at \(frame)")
        return frame
    }
    #endif

    private func runQueueItemSteps(language: String, dark: Bool) {
        let text = NestedStepText(language)
        let app = launch(language: language, dark: dark, arguments: ["--demo-nested-steps", "--demo-tab=queue"])
        let head = app.buttons["queue-head-details-\(readingHead)"]
        show(head, in: app)
        XCTAssertTrue(head.label.contains(text.next(text.sectionTwo, done: 4, total: 12)), head.label)
        capture("Queue item steps 01 Queue page", app)

        activateSettledRow(head, in: queueOverview(app))
        let chapter = stepRow(text.chapterFive, in: app)
        XCTAssertTrue(chapter.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(chapter.label.contains(text.progress(done: 1, total: 4)), chapter.label)
        capture("Queue item steps 02 Queue item detail", app)
        #if os(macOS)
        let headFrame = settledRowFrame(head, in: queueOverview(app))
        #endif
        tap(stepToggle(text.chapterFive, in: app))
        let toast = app.staticTexts[text.checkedWithSteps(text.chapterFive)]
        XCTAssertTrue(toast.waitForExistence(timeout: 3), app.debugDescription)
        XCTAssertTrue(chapter.label.contains(text.progress(done: 4, total: 4)), chapter.label)
        capture("Queue item steps 03 Child steps checked together", app)
        app.buttons["task-step-undo"].pressCompletionUndo()
        XCTAssertTrue(waitForLabel(of: chapter, containing: text.progress(done: 1, total: 4)), chapter.label)

        #if os(macOS)
        XCTAssertEqual(head.frame, headFrame, "Checking a step must not scroll the list")
        #endif
        openStep(chapter, titled: text.chapterFive, in: app)
        #if os(macOS)
        XCTAssertEqual(head.frame, headFrame, "Opening a step must not scroll the list: \(app.debugDescription)")
        #endif
        capture("Queue item steps 04 Step detail", app)
        openStep(stepRow(text.sectionTwo, in: app), titled: text.sectionTwo, in: app)
        let notes = app.descendants(matching: .any)["step-detail-notes"].firstMatch
        XCTAssertEqual(notes.value as? String, text.sectionTwoNotes)
        #if os(macOS)
        XCTAssertEqual(head.frame, headFrame, "Opening a step must not scroll the list")
        assertPinned(app.buttons["queue-item-save"].firstMatch, app.buttons["queue-item-cancel"].firstMatch, in: app)
        #endif
        capture("Queue item steps 05 Step notes", app)
        goBack(from: text.sectionTwo, in: app)
        goBack(from: text.chapterFive, in: app)
        tap(app.buttons["queue-item-save"].firstMatch)

        let timer = app.buttons["queue-head-timer-\(readingHead)"]
        show(timer, in: app)
        activateSettledRow(timer, in: queueOverview(app))
        tap(app.buttons["focus-control-play.fill"])
        respondToPermissionPrompt()
        let current = app.buttons["focus-current-step"]
        XCTAssertTrue(current.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(current.label.contains(text.chapterFive) && current.label.contains(text.sectionTwo), current.label)
        capture("Queue item steps 06 Timer current step", app)
        tap(current)
        XCTAssertTrue(waitForLabel(of: current, containing: text.sectionThree), current.label)
        assertUndoClearsTimerButtons(in: app)
        app.buttons["task-step-undo"].pressCompletionUndo()
        XCTAssertTrue(waitForLabel(of: current, containing: text.sectionTwo), current.label)
        collapseTimer(app.buttons["collapse-timer"], in: app)
    }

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
        tap(app.buttons["task-new"].firstMatch)
        addStep("Book the venue", in: app)
        let toggle = stepToggle("Book the venue", in: app)
        tap(toggle)
        XCTAssertTrue(waitForValue(of: toggle, checked: true), toggle.debugDescription)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        tap(title)
        title.typeText("Plan the offsite")
        XCTAssertFalse(labeled(text.allDone, in: app).waitForExistence(timeout: 3), app.debugDescription)
        XCTAssertEqual(title.value as? String, "Plan the offsite")
        tap(app.buttons["task-detail-cancel"].firstMatch)
    }

    private func addStep(_ title: String, in app: XCUIApplication) {
        let add = app.descendants(matching: .any)["task-step-add"].firstMatch
        show(add, in: app)
        tap(add)
        add.typeText("\(title)\n")
        XCTAssertTrue(stepRow(title, in: app).waitForExistence(timeout: 5), app.debugDescription)
    }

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
        XCTAssertFalse(waitForStepPage(titled: collect, in: app), "Tab kept the focus on the first step")
        if app.descendants(matching: .any)["step-detail-title"].firstMatch.exists {
            app.typeKey("[", modifierFlags: .command)
            XCTAssertTrue(waitForStepPageToClose(in: app), app.debugDescription)
        }

        let charts = stepRow(text.charts, in: app)
        XCTAssertTrue(charts.waitForExistence(timeout: 5), app.debugDescription)
        charts.click()
        app.typeKey(.tab, modifierFlags: .shift)
        XCTAssertTrue(stepRow(text.charts, in: app).exists, app.debugDescription)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertFalse(waitForStepPage(titled: text.charts, in: app), "Shift-Tab kept the focus on a top-level step")
    }

    func testMacStepKeyboardOpensIndentsAndGoesBack() {
        let text = NestedStepText("en")
        let app = launch(language: "en", dark: false, arguments: ["--demo-nested-steps"])
        tap(app.buttons["task-details-\(report)"])
        let charts = stepRow(text.charts, in: app)
        XCTAssertTrue(charts.waitForExistence(timeout: 5), app.debugDescription)
        charts.click()
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(waitForStepPage(titled: text.charts, in: app), app.debugDescription)
        app.typeKey("[", modifierFlags: .command)
        XCTAssertTrue(waitForStepPageToClose(in: app), app.debugDescription)

        let send = stepRow(text.send, in: app)
        send.click()
        app.typeKey(.tab, modifierFlags: [])
        XCTAssertTrue(send.waitForNonExistence(timeout: 3), app.debugDescription)
        let problems = stepRow(text.problems, in: app)
        XCTAssertTrue(problems.label.contains(text.progress(done: 0, total: 1)), problems.label)
        capture("Nested steps Mac 01 Indented with Tab", app)

        problems.doubleClick()
        XCTAssertTrue(waitForStepPage(titled: text.problems, in: app), app.debugDescription)
        let child = stepRow(text.send, in: app)
        XCTAssertTrue(child.waitForExistence(timeout: 3), app.debugDescription)
        child.click()
        app.typeKey(.tab, modifierFlags: .shift)
        XCTAssertTrue(child.waitForNonExistence(timeout: 3), app.debugDescription)
        app.typeKey("[", modifierFlags: .command)
        XCTAssertTrue(waitForStepPageToClose(in: app), app.debugDescription)
        XCTAssertTrue(stepRow(text.send, in: app).waitForExistence(timeout: 3), app.debugDescription)
        capture("Nested steps Mac 02 Outdented with Shift-Tab", app)
    }

    func testMacStepPagesStayInTheInspector() {
        let text = NestedStepText("en")
        let app = launch(language: "en", dark: false, arguments: ["--demo-nested-steps"])
        let detail = app.buttons["task-details-\(report)"]
        let save = app.buttons["task-detail-save"].firstMatch
        let cancel = app.buttons["task-detail-cancel"].firstMatch
        let back = app.buttons["step-back"].firstMatch
        let title = "Write the quarterly review report"
        tap(detail)
        openStepAfterWaiting(text.charts, in: app)
        XCTAssertTrue(waitForLabel(of: back, containing: title), back.label)
        let rowFrame = detail.frame
        let saveFrame = save.frame
        let cancelFrame = cancel.frame
        XCTAssertTrue(detail.isHittable)
        assertPinned(save, cancel, in: app)
        capture("Nested steps Mac 03 First level in the inspector", app)

        openStep(stepRow(text.plan, in: app), titled: text.plan, in: app)
        XCTAssertTrue(waitForLabel(of: back, containing: text.charts), back.label)
        writeNotesAndChildStep(in: app)
        XCTAssertEqual(save.frame, saveFrame)
        XCTAssertEqual(cancel.frame, cancelFrame)
        XCTAssertEqual(detail.frame, rowFrame)
        capture("Nested steps Mac 04 Second level in the inspector", app)

        // Going back keeps the unsaved notes, with the button and with the keyboard.
        back.click()
        XCTAssertTrue(waitForStepPage(titled: text.charts, in: app), app.debugDescription)
        XCTAssertTrue(stepRow(text.plan, in: app).label.contains("\(text.planNotes) Q1-Q2"))
        app.typeKey("[", modifierFlags: .command)
        XCTAssertTrue(waitForStepPageToClose(in: app), app.debugDescription)
        XCTAssertTrue(back.waitForNonExistence(timeout: 3))
        XCTAssertEqual(save.frame, saveFrame)

        // Save works from a step page and keeps the notes of the page below it.
        openStepAfterWaiting(text.charts, in: app)
        save.click()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        tap(detail)
        openStepAfterWaiting(text.charts, in: app)
        XCTAssertTrue(stepRow(text.plan, in: app).label.contains("\(text.planNotes) Q1-Q2"))

        // Another row, and closing the inspector, start again at the first level.
        app.buttons["task-details-22222222-2222-2222-2222-222222222222"].click()
        XCTAssertTrue(waitForStepPageToClose(in: app), app.debugDescription)
        tap(detail)
        openStepAfterWaiting(text.charts, in: app)
        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5))
        tap(detail)
        XCTAssertTrue(stepRow(text.charts, in: app).waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(back.exists)
    }

    /// XCTest can see buttons in a bottom inset without resolving their hit points, so this checks their frames.
    private func assertPinned(_ buttons: XCUIElement..., in app: XCUIApplication) {
        let window = app.windows["next-main"].firstMatch.frame
        for button in buttons {
            XCTAssertTrue(button.exists && window.contains(button.frame), button.debugDescription)
            XCTAssertGreaterThan(button.frame.midY, window.maxY - 60)
        }
    }

    private func openStepAfterWaiting(_ title: String, in app: XCUIApplication) {
        let row = stepRow(title, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        openStep(row, titled: title, in: app)
    }
    #endif

    private func labeled(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }

    private func stepRow(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "task-step-open")
            .matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    private func stepToggle(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "task-step-toggle")
            .matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    private func openStep(_ row: XCUIElement, titled title: String, in app: XCUIApplication) {
        show(row, in: app)
        #if os(macOS)
        row.doubleClick()
        #else
        row.tap()
        #endif
        XCTAssertTrue(waitForStepPage(titled: title, in: app), app.debugDescription)
    }

    private func goBack(from title: String, in app: XCUIApplication) {
        #if os(macOS)
        app.typeKey("[", modifierFlags: .command)
        #else
        app.navigationBars.buttons.firstMatch.tap()
        #endif
        let field = app.descendants(matching: .any)["step-detail-title"].firstMatch
        let closed = NSPredicate { _, _ in !field.exists || (field.value as? String) != title }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: closed, object: nil)], timeout: 5), .completed)
    }

    private func waitForStepPage(titled title: String, in app: XCUIApplication) -> Bool {
        let field = app.descendants(matching: .any)["step-detail-title"].firstMatch
        let opened = NSPredicate { _, _ in field.exists && (field.value as? String) == title }
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: opened, object: nil)], timeout: 5) == .completed
    }

    private func waitForStepPageToClose(in app: XCUIApplication) -> Bool {
        app.descendants(matching: .any)["step-detail-title"].firstMatch.waitForNonExistence(timeout: 5)
    }

    private func waitForLabel(of element: XCUIElement, containing text: String) -> Bool {
        let matches = NSPredicate(format: "label CONTAINS %@", text)
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: matches, object: element)], timeout: 5) == .completed
    }
}
