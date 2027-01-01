import XCTest

#if DEBUG
@MainActor
final class YishiResumeFirstUITests: XCTestCase {
    private let primaryID = "11111111-1111-1111-1111-111111111111"
    private let resumedID = "22222222-2222-2222-2222-222222222222"
    private let otherID = "33333333-3333-3333-3333-333333333333"

    func testEnglishLight() { exercise(language: "en", dark: false) }
    func testChineseDark() { exercise(language: "zh-Hans", dark: true) }

    private func exercise(language: String, dark: Bool) {
        continueAfterFailure = false
        let evidence = "resume-first-\(language)-\(dark ? "dark" : "light")"
        let app = launch(language: language, dark: dark, arguments: [])
        assertHero(primaryID, in: app)
        capture("\(evidence)-automatic", in: app)

        _ = launch(language: language, dark: dark, arguments: ["--demo-resume-running"])
        assertHero(primaryID, in: app)
        capture("\(evidence)-running", in: app)
        if language != "en" {
            checkPreparedStates(evidence: evidence, language: language, dark: dark, in: app)
            return
        }
        #if os(macOS)
        activate(app.buttons["task-timer-\(resumedID)"].firstMatch)
        #else
        activate(app.buttons["mini-timer-open"].firstMatch)
        #endif
        activate(app.buttons["focus-control-stop.fill"].firstMatch)
        let collapse = app.buttons["collapse-timer"].firstMatch
        if collapse.exists && collapse.isHittableAfterBanner() { activate(collapse) }
        assertHero(resumedID, in: app)
        assertHeading(language == "en" ? "Today · 2" : "今天 · 2 项", in: app)
        XCTAssertEqual(app.buttons.matching(identifier: "task-details-\(resumedID)").count, 1)
        capture("\(evidence)-stopped", in: app)

        advanceDay(in: app)
        assertHero(resumedID, in: app)
        assertHeading(language == "en" ? "Today · 2" : "今天 · 2 项", in: app)
        capture("\(evidence)-next-day", in: app)

        _ = launch(language: language, dark: dark, arguments: [
            "--demo-resume-two-visits", "--demo-resume-stopped", "--demo-resume-urgent",
        ])
        assertHero(resumedID, in: app)
        assertOrder([resumedID, otherID, primaryID], in: app)
        capture("\(evidence)-urgent", in: app)

        activate(app.buttons["task-complete-\(resumedID)"].firstMatch)
        XCTAssertTrue(row(resumedID, in: app).waitForNonExistence(timeout: 5))
        // The task timed before it comes first, also ahead of the urgent one.
        assertHero(primaryID, in: app)
        assertOrder([primaryID, otherID], in: app)
        capture("\(evidence)-completed", in: app)

        _ = launch(language: language, dark: dark, arguments: ["--demo-resume-stopped", "--demo-resume-no-today"])
        assertHero(resumedID, in: app)
        assertHeading(language == "en" ? "Priority order · 2" : "优先顺序 · 2 项", in: app)
        capture("\(evidence)-undated-without-today", in: app)

        _ = launch(language: language, dark: dark, arguments: ["--demo-resume-stopped", "--demo-resume-manual"])
        assertHero(otherID, in: app)
        capture("\(evidence)-manual", in: app)
        activate(app.buttons["task-restore-automatic-order"].firstMatch)
        assertHero(resumedID, in: app)
        capture("\(evidence)-restored", in: app)
    }

    /// The headings and rows of the flow above, opened from prepared states. English proves how the app gets there.
    private func checkPreparedStates(evidence: String, language: String, dark: Bool, in app: XCUIApplication) {
        _ = launch(language: language, dark: dark, arguments: ["--demo-resume-stopped"])
        assertHero(resumedID, in: app)
        assertHeading("今天 · 2 项", in: app)
        capture("\(evidence)-stopped", in: app)
        advanceDay(in: app)
        assertHero(resumedID, in: app)
        assertHeading("今天 · 2 项", in: app)
        capture("\(evidence)-next-day", in: app)

        _ = launch(language: language, dark: dark, arguments: ["--demo-resume-stopped", "--demo-resume-urgent"])
        assertHero(resumedID, in: app)
        capture("\(evidence)-urgent", in: app)
        _ = launch(language: language, dark: dark, arguments: ["--demo-resume-stopped", "--demo-resume-no-today"])
        assertHeading("优先顺序 · 2 项", in: app)
        capture("\(evidence)-undated-without-today", in: app)
        _ = launch(language: language, dark: dark, arguments: ["--demo-resume-stopped", "--demo-resume-manual"])
        XCTAssertTrue(app.buttons["task-restore-automatic-order"].firstMatch.waitForExistence(timeout: 5))
        capture("\(evidence)-manual", in: app)
    }

    func testUrgentTaskStaysFirstAfterItsBreakEnglishLight() { checkUrgentTaskAfterItsBreak(language: "en", dark: false) }
    func testUrgentTaskStaysFirstAfterItsBreakChineseDark() { checkUrgentTaskAfterItsBreak(language: "zh-Hans", dark: true) }

    /// Three tasks are at risk today. The one ranked last is timed, so it leads the list from then on.
    private func checkUrgentTaskAfterItsBreak(language: String, dark: Bool) {
        continueAfterFailure = false
        let evidence = "urgent-break-over-\(language)-\(dark ? "dark" : "light")"
        let app = launch(language: language, dark: dark, arguments: ["--demo-resume-break-over"])
        XCTAssertTrue(row(otherID, in: app).waitForExistence(timeout: 5))
        capture(evidence, in: app)
        assertOrder([otherID, primaryID, resumedID], in: app)

        #if os(macOS)
        activate(app.buttons["task-timer-\(otherID)"].firstMatch)
        #else
        activate(app.buttons["mini-timer-open"].firstMatch)
        #endif
        activate(app.buttons["focus-control-play.fill"].firstMatch)
        activate(app.buttons["focus-control-stop.fill"].firstMatch)
        let collapse = app.buttons["collapse-timer"].firstMatch
        if collapse.exists && collapse.isHittableAfterBanner() { activate(collapse) }
        assertHero(otherID, in: app)
        assertOrder([otherID, primaryID, resumedID], in: app)
        capture("\(evidence)-stopped", in: app)
    }

    func testRunningRowsSayInProgressOnceEnglish() { checkInProgressSpokenOnce(language: "en") }
    func testRunningRowsSayInProgressOnceChinese() { checkInProgressSpokenOnce(language: "zh-Hans") }

    /// The running row shows an "In progress" mark, so its spoken value must not repeat it.
    private func checkInProgressSpokenOnce(language: String) {
        continueAfterFailure = false
        let inProgress = language == "en" ? "In progress" : "进行中"
        let app = launch(language: language, dark: false, arguments: ["--demo-resume-running"])
        assertHero(primaryID, in: app)
        assertSpokenOnce(inProgress, row: row(resumedID, in: app), evidence: "in-progress-standard-row-\(language)", in: app)

        _ = launch(language: language, dark: false, arguments: ["--demo-resume-stopped"])
        assertHero(resumedID, in: app)
        activate(app.buttons["task-timer-\(resumedID)"].firstMatch)
        activate(app.buttons["focus-control-play.fill"].firstMatch)
        let collapse = app.buttons["collapse-timer"].firstMatch
        activate(collapse)
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5))
        // The running row keeps the first place.
        XCTAssertLessThan(row(resumedID, in: app).frame.midY, row(primaryID, in: app).frame.midY)
        assertSpokenOnce(inProgress, row: row(resumedID, in: app), evidence: "in-progress-next-row-\(language)", in: app)
    }

    #if os(iOS)
    /// At accessibility text sizes the header is a list row. Only the button may restore the automatic order.
    func testHeaderRowTapKeepsManualOrder() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false, arguments: [
            "--demo-resume-manual", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        let restore = app.buttons["task-restore-automatic-order"].firstMatch
        let title = app.staticTexts["task-priority-title"].firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 5) && title.waitForExistence(timeout: 5))
        XCTAssertFalse(title.frame.intersects(restore.frame), "The title must lie outside the button.")
        // Lift the header clear of the tab bar. Drag in the leading margin, outside the radar.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.8))
        start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -250)),
                    withVelocity: .slow, thenHoldForDuration: 0.4)
        capture("header-row-manual-order", in: app)

        activate(title)
        XCTAssertFalse(restore.waitForNonExistence(timeout: 2), "Tapping the header title must keep the manual order.")
        capture("header-row-after-title-tap", in: app)

        activate(restore)
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5), "The button itself must still restore the order.")
    }
    #endif

    private func assertSpokenOnce(_ text: String, row: XCUIElement, evidence: String, in app: XCUIApplication) {
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let spoken = "\(row.label) | \(row.value as? String ?? "")"
        capture(evidence, in: app)
        XCTAssertEqual(spoken.components(separatedBy: text).count - 1, 1, "VoiceOver reads: \(spoken)")
    }

    private func launch(language: String, dark: Bool, arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        if app.state != .notRunning && app.state != .unknown { app.terminate() }
        app.launchArguments = [
            "--seed-demo", "--demo-resume-first", "--demo-later-clock-control", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ] + arguments
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
    }

    private func row(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["task-details-\(id)"].firstMatch
    }

    /// The order stays the same, so the date of the other task shows that the next day has come.
    private func advanceDay(in app: XCUIApplication) {
        let due = row(primaryID, in: app).label
        activate(app.buttons["task-test-advance-day"].firstMatch)
        XCTAssertTrue(becomesTrue(within: 5) { row(primaryID, in: app).label != due }, due)
    }

    private func assertOrder(_ ids: [String], in app: XCUIApplication) {
        let shown = ids.sorted { row($0, in: app).frame.midY < row($1, in: app).frame.midY }
        XCTAssertEqual(shown, ids)
    }

    private func assertHero(_ id: String, in app: XCUIApplication) {
        let task = row(id, in: app)
        let isHero = NSPredicate { _, _ in task.exists && app.firstPlanningRow.identifier == task.identifier }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: isHero, object: nil)], timeout: 5), .completed)
    }

    private func assertHeading(_ expected: String, in app: XCUIApplication) {
        let heading = app.descendants(matching: .any)["task-priority-header"].firstMatch
        #if os(macOS)
        let titles = app.descendants(matching: .any).matching(identifier: "task-priority-title")
        let title = titles.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), heading.debugDescription)
        XCTAssertEqual(titles.count, 1, heading.debugDescription)
        XCTAssertEqual(title.label, expected)
        #else
        let label = heading.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", expected, expected))
        XCTAssertTrue(label.firstMatch.waitForExistence(timeout: 5), heading.debugDescription)
        #endif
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
}
#endif
