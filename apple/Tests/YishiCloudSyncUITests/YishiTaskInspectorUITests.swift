import Vision
import XCTest
#if os(iOS)
import UIKit
#endif

@MainActor
extension XCUIElement {
    func pressCompletionUndo() {
        XCTAssertTrue(waitForExistence(timeout: 2))
        #if os(macOS)
        // XCTest can see the button in the inset without resolving its hit point.
        coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        #else
        tap()
        #endif
    }
}

@MainActor
extension YishiTaskFirstUITests {
    func completeAndUndo(in app: XCUIApplication) {
        tap(app.buttons["focus-complete"])
        app.buttons["task-completion-undo"].pressCompletionUndo()
    }

    func testRecurringTasksEnglishLight() { runRecurringTaskFlow(language: "en", dark: false) }
    func testRecurringTasksEnglishDark() { runRecurringTaskFlow(language: "en", dark: true) }
    func testRecurringTasksChineseLight() { runRecurringTaskFlow(language: "zh-Hans", dark: false) }
    func testRecurringTasksChineseDark() { runRecurringTaskFlow(language: "zh-Hans", dark: true) }

    #if os(macOS)
    func testRecurringTasksMinimumWidthEnglish() { runRecurringTaskFlow(language: "en", dark: false, minimumWidth: true) }
    func testRecurringTasksMinimumWidthChinese() {
        runRecurringTaskFlow(language: "zh-Hans", dark: true, minimumWidth: true)
    }
    #endif

    func testInspectorEnglishLight() { captureInspector(language: "en", dark: false) }
    func testInspectorEnglishDark() { captureInspector(language: "en", dark: true) }
    func testInspectorChineseLight() { captureInspector(language: "zh-Hans", dark: false) }
    func testInspectorChineseDark() { captureInspector(language: "zh-Hans", dark: true) }

    private func captureInspector(language: String, dark: Bool) {
        let app = launch(language: language, dark: dark)
        let details = app.buttons["task-details-\(report)"]
        #if os(macOS)
        let window = app.mainTestWindow
        let cancel = app.buttons[language == "en" ? "Cancel" : "取消"].firstMatch
        if !app.taskSidebarRow.exists { tap(app.sidebarToolbarButton) }
        resize(window, to: 720)
        activate(details)
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        resize(window, to: 720)
        capture("Inspector minimum", app)
        tap(cancel)
        resize(window, to: 1250)
        activate(details)
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        capture("Inspector wide", app)
        #else
        show(details, in: app)
        activate(details)
        XCTAssertTrue(app.buttons["task-detail-save"].waitForExistence(timeout: 5))
        capture("Task details", app)
        #endif
    }

    #if os(iOS)
    func testInspectorTitleReturnSavesEdit() throws {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let details = app.buttons["task-details-\(report)"]
        show(details, in: app)
        tap(details)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        title.typeText(" revised")
        let editedTitle = try XCTUnwrap(title.value as? String)
        XCTAssertTrue(editedTitle.contains("revised"))
        title.typeText("\n")
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        show(details, in: app)
        tap(details)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, editedTitle.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func testInspectorTitleReturnOverSelectionSavesTitle() throws {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let details = app.buttons["task-details-\(report)"]
        show(details, in: app)
        tap(details)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let originalTitle = try XCTUnwrap(title.value as? String)
        title.doubleTap()
        title.typeText("\n")
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        show(details, in: app)
        tap(details)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, originalTitle)
    }

    func testInspectorTitlePastesMultilineTextOnOneLine() throws {
        continueAfterFailure = false
        // Use the same-day fixture and a plain-word title for the system edit menu.
        let app = launch(language: "en", dark: false, arguments: ["--demo-task-title=Review and submit expense receipts"])
        let details = app.buttons["task-details-\(report)"]
        show(details, in: app)
        tap(details)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        UIPasteboard.general.string = "Buy milk\nand eggs"
        title.doubleTap()
        let paste = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Paste")).firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        let allowPaste = app.alerts.buttons["Allow Paste"].firstMatch
        if allowPaste.exists { allowPaste.tap() }
        let pasted = try XCTUnwrap(title.value as? String)
        XCTAssertTrue(pasted.contains("Buy milk and eggs"), pasted)
        tap(app.buttons["task-detail-save"].firstMatch)
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        show(details, in: app)
        tap(details)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, pasted.trimmingCharacters(in: .whitespacesAndNewlines))
        XCTAssertFalse(pasted.contains(where: \.isNewline))
    }
    #endif

    #if os(macOS)
    func testTaskInspectorKeepsPlanningUsableAtMinimumWindowWidth() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: true, arguments: ["--mac-ui-test-window-width=780"])
        let window = app.mainTestWindow
        let sidebar = app.taskSidebarRow
        if !sidebar.exists { tap(app.sidebarToolbarButton) }
        XCTAssertEqual(window.frame.width, 780, accuracy: 2)
        XCTAssertTrue(sidebar.exists)
        capture("Inspector narrow before opening", app)

        let details = app.buttons["task-details-\(report)"]
        tap(details)
        XCTAssertTrue(app.buttons["task-detail-save"].waitForExistence(timeout: 5))
        capture("Inspector narrow en-dark", app)
        XCTAssertTrue(sidebar.waitForNonExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(window.frame.width, 862)
        assertPlanningIsVisible(in: app)
        tap(app.buttons["Cancel"].firstMatch)
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
        capture("Inspector closed sidebar restored", app)
        app.typeKey("s", modifierFlags: [.control, .command])
        XCTAssertTrue(sidebar.waitForNonExistence(timeout: 5))
        app.typeKey("s", modifierFlags: [.control, .command])
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
    }

    func testInspectorKeepsPlanningUsableWhenResizing() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let window = app.mainTestWindow
        let sidebar = app.taskSidebarRow
        if !sidebar.exists { tap(app.sidebarToolbarButton) }
        resize(window, to: 1250)
        XCTAssertGreaterThanOrEqual(window.frame.width, 1200)
        tap(app.buttons["task-details-\(report)"])
        XCTAssertTrue(app.buttons["task-detail-save"].waitForExistence(timeout: 5))
        XCTAssertTrue(sidebar.exists)
        assertPlanningIsVisible(in: app)

        let frame = window.frame
        let divider = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.width - 310, dy: frame.height / 2))
        divider.click(forDuration: 0.1, thenDragTo: divider.withOffset(CGVector(dx: -100, dy: 0)))
        resize(window, to: 700)
        XCTAssertTrue(sidebar.waitForNonExistence(timeout: 5))
        assertPlanningIsVisible(in: app)
    }

    private func assertPlanningIsVisible(in app: XCUIApplication) {
        let window = app.mainTestWindow
        let row = app.descendants(matching: .any)["task-row-\(report)"].firstMatch
        let radar = app.descendants(matching: .any)["planning-radar"].firstMatch
        let list = app.descendants(matching: .any)["planning-list"].firstMatch
        XCTAssertTrue(radar.exists && list.exists)
        XCTAssertGreaterThanOrEqual(radar.frame.union(list.frame).width + 32, 550)
        XCTAssertTrue(window.frame.contains(radar.frame))
        XCTAssertGreaterThan(radar.frame.width, 220)
        XCTAssertGreaterThanOrEqual(row.frame.minX, list.frame.minX - 1)
        XCTAssertLessThanOrEqual(row.frame.maxX, list.frame.maxX + 1)
        XCTAssertGreaterThanOrEqual(row.frame.width, 230)
        XCTAssertTrue(window.frame.contains(row.frame))
        XCTAssertTrue(app.buttons["task-timer-\(report)"].isHittable)
        let dot = app.buttons["Radar point: Finalize DynamoDB single-table design"].firstMatch
        XCTAssertTrue(dot.isHittable)
    }

    func testInspectorRendersFullSeededTitle() throws {
        let app = launch(language: "en", dark: false)
        resize(app.mainTestWindow, to: 720)
        tap(app.buttons["task-details-\(report)"])
        try assertRenderedInspectorTitle(in: app)
    }

    func assertMacRadarShowsToday(in app: XCUIApplication) {
        let callout = app.buttons["radar-callout-\(report)"]
        if !callout.waitForExistence(timeout: 2) {
            tap(app.descendants(matching: .any)["radar-task-\(report)"].firstMatch)
        }
        XCTAssertTrue(callout.waitForExistence(timeout: 5))
        let text = [callout.label, callout.value as? String ?? ""] + callout.staticTexts.allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(text.contains { $0.hasSuffix("· Due today") }, text.joined(separator: " / "))
    }

    private func assertRenderedInspectorTitle(in app: XCUIApplication) throws {
        let title = "Finalize DynamoDB single-table design"
        let window = app.mainTestWindow
        let field = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, title)

        let screenshot = try XCTUnwrap(window.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let bounds = window.frame
        let region = field.frame.insetBy(dx: -2, dy: -2)
        let scale = CGFloat(screenshot.width) / bounds.width
        let crop = CGRect(
            x: (region.minX - bounds.minX) * scale, y: (region.minY - bounds.minY) * scale,
            width: region.width * scale, height: region.height * scale
        )
        let image = try XCTUnwrap(screenshot.cropping(to: crop))
        let request = VNRecognizeTextRequest()
        try request.recognizeMacScreenshot(image)
        let rendered = request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
        XCTAssertEqual(rendered, title)
    }

    private func resize(_ window: XCUIElement, to width: CGFloat) {
        let frame = window.frame
        let growth = width - frame.width
        if growth > frame.minX {
            // Keep the left-edge drag on screen while growing the window.
            let titleBar = window.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.025))
            titleBar.click(forDuration: 0.1, thenDragTo: titleBar.withOffset(CGVector(dx: growth, dy: 0)))
        }
        let handle = window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.55))
            .withOffset(CGVector(dx: 1, dy: 0))
        handle.click(forDuration: 0.1, thenDragTo: handle.withOffset(CGVector(dx: -growth, dy: 0)))
    }
    #endif
}

@MainActor
private extension YishiTaskFirstUITests {
    func runRecurringTaskFlow(language: String, dark: Bool, minimumWidth: Bool = false) {
        continueAfterFailure = false
        #if os(iOS)
        let app = launch(language: language, dark: dark, arguments: ["--demo-no-animations"])
        #else
        let app = launch(language: language, dark: dark)
        #endif
        expandRecurringTestWindow(in: app)
        let chinese = language == "zh-Hans"
        let title = "Recurring test report"
        let notes = "Bring the agenda\nAttach the notes"
        let name = "\(language) \(dark ? "dark" : "light")"
        let save = app.buttons["task-detail-save"].firstMatch
        tap(app.buttons["task-new"].firstMatch)
        #if os(iOS)
        selectDailyRecurrence(chinese: chinese, in: app)
        #endif
        typeRecurrenceText(title, into: "task-detail-title", in: app)
        typeRecurrenceText(notes, into: "task-detail-notes", in: app)
        #if os(macOS)
        selectDailyRecurrence(chinese: chinese, in: app)
        #endif
        tap(save)
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        let original = recurrenceDetails(titled: title, in: app)
        reachRecurrenceControl(original, in: app)
        let originalID = String(original.identifier.dropFirst("task-details-".count))
        let shortSubtitleHeight = original.frame.height
        let complete = app.buttons["task-complete-\(originalID)"]
        let undo = app.buttons["task-completion-undo"]
        verifyDailyUndoBanner(complete: complete, undo: undo, chinese: chinese, in: app)
        reachRecurrenceControl(original, in: app)
        tap(original)
        selectRepeatOption(chinese ? "自定义" : "Custom", from: "task-repeat-picker", in: app)
        selectRepeatOption(chinese ? "每周" : "Weekly", from: "task-repeat-frequency", in: app)
        chooseRecurrenceWeekdays(in: app, longLabel: chinese)
        captureRecurrence("Recurring controls \(name)", app)
        tap(save)
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        reachRecurrenceControl(complete, in: app)
        tap(complete)
        undo.pressCompletionUndo()
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        reachRecurrenceControl(complete, in: app)
        tap(complete)
        // The completion banner can cover a successor row that XCTest reports as hittable.
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))

        expandLaterForSuccessor(titled: title, chinese: chinese, in: app)
        let successor = recurrenceDetails(titled: title, in: app)
        reachRecurrenceControl(successor, in: app)
        XCTAssertNotEqual(successor.identifier, "task-details-\(originalID)")
        captureRecurrenceList(successor, height: shortSubtitleHeight, chinese: chinese, name: name, in: app)
        #if os(macOS)
        if minimumWidth {
            captureMinimumWidthRecurrenceList(successor, height: shortSubtitleHeight, chinese: chinese, name: name, in: app)
            return
        }
        #endif
        let successorID = successor.identifier
        tap(successor)
        let notesField = app.descendants(matching: .any)["task-detail-notes"].firstMatch
        XCTAssertTrue(notesField.waitForExistence(timeout: 5))
        XCTAssertEqual(notesField.value as? String, notes)
        captureRecurrence("Recurring successor and notes \(name)", app)
        let cancel = app.buttons["task-detail-cancel"].firstMatch
        tap(cancel)
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5))

        restoreAndDeleteRecurringTasks(originalID: originalID, successorID: successorID, chinese: chinese, undo: undo, in: app)
    }

    func selectDailyRecurrence(chinese: Bool, in app: XCUIApplication) {
        selectRepeatOption(chinese ? "每天" : "Daily", from: "task-repeat-picker", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["task-due-date"].firstMatch.exists)
    }

    func restoreAndDeleteRecurringTasks(
        originalID: String, successorID: String, chinese: Bool, undo: XCUIElement, in app: XCUIApplication
    ) {
        expandCompletedTasks(chinese: chinese, undo: undo, in: app)
        let restore = app.buttons["task-restore-\(originalID)"]
        reachRecurrenceControl(restore, in: app)
        tap(restore)
        let restored = app.buttons["task-details-\(originalID)"]
        reachRecurrenceControl(restored, in: app, towardTop: true)

        let repeating = app.buttons[successorID]
        reachRecurrenceControl(repeating, in: app)
        tap(repeating)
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
        let confirm = app.buttons.matching(NSPredicate(
            format: "identifier == %@ OR label == %@", "task-confirm-delete", chinese ? "删除" : "Delete"
        )).firstMatch
        tap(confirm)
        XCTAssertTrue(repeating.waitForNonExistence(timeout: 5))
        reachRecurrenceControl(restored, in: app, towardTop: true)
    }

    func verifyDailyUndoBanner(complete: XCUIElement, undo: XCUIElement, chinese: Bool, in app: XCUIApplication) {
        reachRecurrenceControl(complete, in: app)
        tap(complete)
        XCTAssertTrue(app.staticTexts[chinese ? "已完成 · 下次 明天" : "Completed · Next Tomorrow"].firstMatch.exists)
        undo.pressCompletionUndo()
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
    }

    func expandLaterForSuccessor(titled title: String, chinese: Bool, in app: XCUIApplication) {
        let label = NSPredicate(format: "label BEGINSWITH %@", chinese ? "稍后 · " : "Later · ")
        #if os(macOS)
        let later = app.disclosureTriangles.matching(label).firstMatch
        reachRecurrenceControl(later, in: app)
        if (later.value as? Int) == 0 {
            later.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 26, dy: 6)).click()
        }
        #else
        if recurrenceDetails(titled: title, in: app).exists { return }
        let later = app.buttons.matching(label).firstMatch
        reachRecurrenceControl(later, in: app)
        later.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 20, dy: 16)).tap()
        #endif
    }

    func captureRecurrenceList(_ task: XCUIElement, height: CGFloat, chinese: Bool, name: String, in app: XCUIApplication) {
        XCTAssertTrue(task.label.contains(chinese ? "每周" : "Weekly on"))
        XCTAssertLessThanOrEqual(task.frame.height, height + 1, "The subtitle should stay on one line.")
        captureRecurrence("Recurring Tasks list \(name)", app)
    }

    #if os(macOS)
    func captureMinimumWidthRecurrenceList(
        _ task: XCUIElement, height: CGFloat, chinese: Bool, name: String, in app: XCUIApplication
    ) {
        let window = app.mainTestWindow
        resize(window, to: 700)
        XCTAssertEqual(window.frame.width, 780, accuracy: 2)
        reachRecurrenceControl(task, in: app)
        XCTAssertTrue(task.label.contains(chinese ? "每周" : "Weekly on"))
        captureRecurrence("Recurring minimum-width list \(name)", app)
        XCTAssertLessThanOrEqual(task.frame.height, height + 1, "The subtitle should stay on one line at minimum width.")
    }
    #endif

    func chooseRecurrenceWeekdays(in app: XCUIApplication, longLabel: Bool) {
        let days: [Locale.Weekday] = longLabel
            ? [.monday, .tuesday, .wednesday, .thursday, .friday, .sunday]
            : [.monday]
        for day in days {
            let toggle = app.descendants(matching: .any)["task-repeat-weekday-\(day.rawValue)"].firstMatch
            reachRecurrenceControl(toggle, in: app, editor: true)
            tap(toggle)
        }
    }

    func expandRecurringTestWindow(in app: XCUIApplication) {
        #if os(macOS)
        let window = app.mainTestWindow
        let frame = window.frame
        if frame.height < 900 {
            let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 0.998, dy: 0.998))
            corner.click(forDuration: 0.1, thenDragTo: corner.withOffset(CGVector(dx: 0, dy: 900 - frame.height)))
        }
        #endif
    }

    func captureRecurrence(_ name: String, _ app: XCUIApplication) {
        capture(name, app)
        #if os(macOS)
        app.activate()
        #endif
    }

    func expandCompletedTasks(chinese: Bool, undo: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))
        let label = NSPredicate(format: "label BEGINSWITH %@", chinese ? "已完成 · " : "Completed · ")
        #if os(macOS)
        app.scrollViews["task-planning-scroll"].firstMatch.scroll(byDeltaX: 0, deltaY: -420)
        let disclosure = app.disclosureTriangles.matching(label).firstMatch
        reachRecurrenceControl(disclosure, in: app)
        XCTAssertEqual(disclosure.value as? Int, 0)
        disclosure.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 26, dy: 6)).click()
        XCTAssertEqual(disclosure.value as? Int, 1)
        #else
        let disclosure = app.buttons.matching(label).firstMatch
        reachRecurrenceControl(disclosure, in: app)
        tap(disclosure)
        #endif
    }

    func recurrenceDetails(titled title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "task-details-", title
        )).firstMatch
    }

    func typeRecurrenceText(_ text: String, into identifier: String, in app: XCUIApplication) {
        let field = app.descendants(matching: .any)[identifier].firstMatch
        tap(field)
        field.typeText(text)
    }

    func selectRepeatOption(_ name: String, from identifier: String, in app: XCUIApplication) {
        let picker = app.descendants(matching: .any)[identifier].firstMatch
        reachRecurrenceControl(picker, in: app, editor: true)
        #if os(macOS)
        let anchor = picker.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        anchor.hover()
        // Keep the press brief so the native popup stays open for the following click.
        anchor.click(forDuration: 0.02, thenDragTo: anchor.withOffset(CGVector(dx: 2, dy: 0)))
        app.menuItems[name].firstMatch.click()
        XCTAssertEqual(picker.value as? String, name)
        #else
        tap(picker)
        tap(app.buttons[name].firstMatch)
        #endif
    }

    func reachRecurrenceControl(
        _ element: XCUIElement, in app: XCUIApplication, towardTop: Bool = false, editor: Bool = false
    ) {
        #if os(macOS)
        reachMacRecurrenceControl(element, in: app, towardTop: towardTop, editor: editor)
        #else
        for _ in 0..<6 {
            if element.exists && element.isHittable { return }
            if editor {
                let form = app.collectionViews["task-detail-form"].firstMatch
                let target = form.exists ? form : app
                let start = target.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.54))
                let end = target.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.22))
                start.press(forDuration: 0.05, thenDragTo: end)
            } else {
                let list = app.scrollViews["task-planning-scroll"].firstMatch
                let target = list.exists ? list : app
                let frame = target.frame
                let needsEarlierRows = element.exists ? element.frame.minY < frame.minY : towardTop
                let direction: CGFloat = needsEarlierRows ? 1 : -1
                let start = target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                let distance = frame.height * 0.3
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: direction * distance)))
            }
        }
        if !element.exists || !element.isHittable {
            XCTFail("Unable to reach \(element)\n\(app.debugDescription)")
        }
        #endif
    }

    #if os(macOS)
    func reachMacRecurrenceControl(_ element: XCUIElement, in app: XCUIApplication, towardTop: Bool, editor: Bool) {
        let target = editor ? app.descendants(matching: .any)["task-detail-form"].firstMatch
            : app.scrollViews["task-planning-scroll"].firstMatch
        for attempt in 0...5 {
            guard target.exists || target.waitForExistence(timeout: 5) else { break }
            let frame = element.exists ? element.frame : nil
            let viewport = target.frame
            // XCTest can report a list row as hittable with only a sliver in the scroll view.
            let fits = frame.map { editor || ($0.minY >= viewport.minY && $0.maxY <= viewport.maxY) } ?? false
            if fits && element.isHittable { return }
            guard attempt < 5 else { break }
            let scrollTowardTop = editor ? towardTop : frame.map { $0.minY < viewport.minY } ?? towardTop
            target.scroll(byDeltaX: 0, deltaY: scrollTowardTop ? 220 : -220)
        }
        XCTFail("Unable to bring \(element) fully into view\n\(app.debugDescription)")
    }
    #endif
}
