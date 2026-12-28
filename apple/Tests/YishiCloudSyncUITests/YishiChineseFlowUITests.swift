import XCTest

/// The Chinese dark passes of the longer flows. Each one opens every page and state that the English flow reaches, takes
/// the same pictures and lets `attachPage` check them. What the controls do is proven once, by the English flow.
@MainActor
extension YishiTaskFirstUITests {
    /// Every page and state of the flow in Chinese. English proves what the controls do.
    func openPagesOfTheFlow(
        first: XCUIElement, second: XCUIElement, returnControl: XCUIElement, in app: XCUIApplication
    ) {
        let collapse = app.buttons["collapse-timer"]
        show(first, in: app)
        activate(first)
        XCTAssertTrue(app.sliders["focus-dial"].firstMatch.waitForExistence(timeout: 5))
        capture("02 Timer preset", app)
        tap(app.buttons["focus-control-play.fill"])
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].waitForExistence(timeout: 5))
        // iOS asks once per simulator, over the page of the picture.
        respondToPermissionPrompt()
        capture("04 Running timer", app)
        collapseTimer(collapse, in: app)
        capture("05 Running task after closing the timer", app)
        assertRunningTask(app.descendants(matching: .any)["task-row-\(report)"].firstMatch, in: app, language: "zh-Hans")
        app.setTimerPaused(true, from: returnControl) { capture("06 Paused timer", app) }
        XCTAssertTrue(returnControl.waitForExistence(timeout: 5))
        XCTAssertTrue((returnControl.value as? String)?.hasPrefix("已暂停") == true, returnControl.debugDescription)

        show(second, in: app)
        activate(second)
        let confirm = matchingButton(app, "timer-switch-confirm", ["结束当前计时并切换"])
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        capture("07 Switch confirmation", app)
        tap(confirm)
        tap(app.buttons["focus-control-play.fill"])
        tap(app.buttons["focus-control-stop.fill"])
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5))
        capture("08 Stopped and highlighted", app)
        setReminder(in: app)
    }

    /// Opens the task and presses Delete, which asks first.
    func askToDelete(_ task: XCUIElement, in app: XCUIApplication) {
        tap(task)
        let delete = app.buttons["task-detail-delete"].firstMatch
        #if os(macOS)
        let form = app.descendants(matching: .any)["task-detail-form"].firstMatch
        let cancel = app.buttons["task-detail-cancel"].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        // Delete is the final form row. Move it clear of the pinned inspector footer
        // before clicking: AppKit can report the button as hittable under the footer.
        form.scroll(byDeltaX: 0, deltaY: -form.frame.height)
        #endif
        reachRecurrenceControl(delete, in: app, editor: true)
        #if os(macOS)
        XCTAssertLessThanOrEqual(delete.frame.maxY, cancel.frame.minY)
        #endif
        tap(delete)
    }

    func captureDeleteQuestion(for task: XCUIElement, name: String, in app: XCUIApplication) {
        askToDelete(task, in: app)
        XCTAssertTrue(app.buttons["task-confirm-delete"].firstMatch.waitForExistence(timeout: 5)
            || app.buttons["删除"].firstMatch.exists)
        captureRecurrence("Recurring delete question \(name)", app)
    }
}

@MainActor
extension YishiScheduleUITests {
    /// Every page of the flow in Chinese, with its dates. English proves scrolling, selection and the way back to today.
    func openPagesOfTheFlow(in app: XCUIApplication, breakdown: XCUIElement, language: String) {
        #if os(iOS)
        activate(breakdown)
        #endif
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "schedule-task-")).firstMatch
        #if os(macOS)
        if !row.exists { activate(breakdown) }
        #endif
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture("03 Breakdown", app)
        #if os(iOS)
        activate(app.buttons["schedule-breakdown-done"].firstMatch)
        #else
        activate(breakdown)
        XCTAssertTrue(row.waitForNonExistence(timeout: 4))
        #endif
        exerciseCalendar(in: app, language: language)
        exerciseDatePicker(in: app, language: language)
        moveDay(in: app, forward: false)
        assertDate(in: app, language: language, day: date(offset: -1))
        capture("04 Past day", app)
        chooseScheduleAgain(in: app)
        assertDate(in: app, language: language, day: .now)
        moveDay(in: app, forward: true)
        assertDate(in: app, language: language, day: date(offset: 1))
        capture("05 Future day", app)
        exerciseEmptyCalendarDay(in: app, language: language)
    }
}
