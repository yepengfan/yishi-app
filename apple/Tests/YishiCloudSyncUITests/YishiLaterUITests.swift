import XCTest

#if DEBUG
/// The demo clock stands at noon on December 16, 2026. The later tasks of the demo have four on every day.
@MainActor
final class YishiLaterUITests: XCTestCase {
    private let repeating = "11111111-1111-1111-1111-111111111111"
    private let future = "22222222-2222-2222-2222-222222222222"
    private let undated = "33333333-3333-3333-3333-333333333333"
    private let wholeDay = "A0000000-0000-4000-8000-000000000000"
    private let morning = "A0000000-0000-4000-8000-000000000001"
    private let lease = "A0000000-0000-4000-8000-000000000011"

    func testPageFlowEnglishLight() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-later-tasks=14", "--demo-completed=8"])
        let link = app.buttons["tasks-later"].firstMatch
        app.reachTasksSubpage(link)
        XCTAssertEqual(link.label, "Later · 15")
        XCTAssertGreaterThan(app.buttons["tasks-completed"].firstMatch.frame.minY, link.frame.minY)
        let place = link.frame
        attachPage("en-light tasks", app)
        activate(link)

        // The nearest day comes first, and in it a task without a time.
        let row = app.buttons["task-details-\(wholeDay)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let top = row.frame
        XCTAssertLessThan(top.minY, app.buttons["task-details-\(morning)"].firstMatch.frame.minY)
        let page = app.descendants(matching: .any)["later-tasks-scroll"].firstMatch
        for day in ["Tomorrow", "Fri, Dec 18"] {
            let named = NSPredicate(format: "label == %@ OR value == %@", day, day)
            XCTAssertTrue(page.descendants(matching: .any).matching(named).firstMatch.exists, day)
        }
        attachPage("en-light later", app)

        app.searchTasks("LEASE")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["task-details-\(lease)"].firstMatch.exists)
        attachPage("en-light search", app)
        app.endTaskSearch()
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        completeAndMove(row, in: app)
        XCTAssertEqual(row.frame.minY, top.minY, accuracy: 1)
        useTimer(on: row, in: app)
        app.goBackToTasks()
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertEqual(link.frame.minY, place.minY, accuracy: 1, "Tasks must stay where it was.")
        XCTAssertEqual(link.label, "Later · 15")
    }

    /// A timer that was opened on the page goes back to it, whether it is put away, stopped or its task is completed.
    private func useTimer(on row: XCUIElement, in app: XCUIApplication) {
        let timer = app.buttons["task-timer-\(wholeDay)"].firstMatch
        let page = app.descendants(matching: .any)["later-tasks-scroll"].firstMatch
        activate(timer)
        activate(app.buttons["focus-control-play.fill"].firstMatch)
        activate(app.buttons["collapse-timer"].firstMatch)
        XCTAssertTrue(page.waitForExistence(timeout: 5), "The timer was put away.")
        XCTAssertTrue(row.exists)
        #if os(macOS)
        activate(timer)
        #else
        activate(app.buttons["mini-timer-open"].firstMatch)
        #endif
        activate(app.buttons["focus-control-stop.fill"].firstMatch)
        XCTAssertTrue(page.waitForExistence(timeout: 5), "The timer was stopped.")
        XCTAssertTrue(row.exists)
        attachPage("en-light after the timer", app)
        activate(timer)
        let complete = app.buttons["focus-complete"].firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        #if os(macOS)
        // XCTest does not resolve the hit point of this circle before it clicks.
        complete.click()
        #else
        complete.tap()
        #endif
        XCTAssertTrue(page.waitForExistence(timeout: 5), "The task was completed.")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        app.buttons["task-completion-undo"].firstMatch.pressCompletionUndo()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    /// Both can be undone, and the row comes back to its place.
    private func completeAndMove(_ row: XCUIElement, in app: XCUIApplication) {
        activate(app.buttons["task-complete-\(wholeDay)"].firstMatch)
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        attachPage("en-light completed", app)
        #if os(macOS)
        app.typeKey("z", modifierFlags: .command)
        #else
        app.buttons["task-completion-undo"].firstMatch.pressCompletionUndo()
        #endif
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        #if os(macOS)
        row.rightClick()
        let today = app.menuItems.matching(NSPredicate(format: "title == 'Move to Today'")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 5), app.debugDescription)
        #else
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).press(
            forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)),
            withVelocity: .default, thenHoldForDuration: 0.1
        )
        let today = app.buttons["Today"].firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        attachPage("en-light swiped", app, allowing: .cutText)
        #endif
        activate(today)
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        attachPage("en-light moved", app)
        app.buttons["task-move-undo"].firstMatch.pressCompletionUndo()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    /// The last task leaves an empty page, and nothing leads back by itself.
    func testPagesChineseDark() {
        let app = launch(language: "zh-Hans", dark: true, arguments: ["--demo-completed=8"])
        let link = app.buttons["tasks-later"].firstMatch
        app.reachTasksSubpage(link)
        XCTAssertEqual(link.label, "稍后 · 1 项")
        attachPage("zh-dark tasks", app)
        activate(link)
        let row = app.buttons["task-details-\(future)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        attachPage("zh-dark later", app)
        let missing = chineseText("发票", onMac: "invoice")
        app.searchTasks(missing)
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        writesOnPages(missing)
        attachPage("zh-dark nothing found", app)
        app.endTaskSearch()
        activate(app.buttons["task-complete-\(future)"].firstMatch)
        XCTAssertTrue(app.staticTexts["没有稍后的任务"].firstMatch.waitForExistence(timeout: 5))
        attachPage("zh-dark empty", app)
        app.goBackToTasks()
        XCTAssertTrue(app.buttons["tasks-completed"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(link.exists, "Without later tasks Tasks has no row for them.")
    }

    /// Nothing leads away from Tasks by itself. The row of the page says what came to it.
    func testFutureTaskFlow() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-later-clock-control"])
        let original = app.buttons["task-details-\(repeating)"]
        let link = app.buttons["tasks-later"].firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        app.reachTasksSubpage(link)
        XCTAssertEqual(link.label, "Later · 1")

        createTaskDueTomorrow("Tomorrow's report", in: app)
        XCTAssertTrue(becomesTrue(within: 5) { link.exists && link.label == "Later · 2" })
        XCTAssertTrue(link.isSelected, "The row of the page lights up for the new task.")
        link.assertHittable()

        let complete = app.buttons["task-complete-\(repeating)"]
        let undo = app.buttons["task-completion-undo"]
        for _ in 0..<4 where !(complete.exists && complete.isHittable) {
            #if os(macOS)
            app.taskPlanningList.scroll(byDeltaX: 0, deltaY: 380)
            #else
            app.taskPlanningList.swipeDown()
            #endif
        }
        activate(complete)
        undo.pressCompletionUndo()
        XCTAssertTrue(original.waitForExistence(timeout: 3))
        activate(complete)
        XCTAssertTrue(original.waitForNonExistence(timeout: 5))
        app.reachTasksSubpage(link)
        XCTAssertEqual(link.label, "Later · 3", "The next of the series is due tomorrow.")

        // With later tasks only, nothing stands under a header, so Tasks has none.
        let header = app.descendants(matching: .any)["task-priority-header"].firstMatch
        XCTAssertTrue(header.exists)
        activate(app.buttons["task-complete-\(undated)"].firstMatch)
        XCTAssertTrue(header.waitForNonExistence(timeout: 5))
        let dot = app.descendants(matching: .any)["radar-task-\(future)"].firstMatch
        let callout = app.buttons["radar-callout-\(future)"].firstMatch
        activate(dot)
        XCTAssertTrue(callout.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Back to Next"].exists)
        activate(dot)
        XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
        attachPage("en-light later tasks only", app)

        activate(app.buttons["task-test-advance-day"].firstMatch)
        XCTAssertTrue(becomesTrue(within: 5) { link.exists && link.label == "Later · 1" })
        let successor = details(titled: "Finalize DynamoDB single-table design", in: app)
        for _ in 0..<4 where !successor.exists {
            #if os(macOS)
            app.taskPlanningList.scroll(byDeltaX: 0, deltaY: 380)
            #else
            app.taskPlanningList.swipeDown()
            #endif
        }
        XCTAssertTrue(successor.waitForExistence(timeout: 5), "The successor should return at midnight, before its due time.")
    }

    /// A dot shows its name on Tasks. A tap on the name opens the page at the row.
    func testRadarOpensThePageAtTheTask() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-later-tasks=40"])
        let row = app.buttons["task-details-\(future)"].firstMatch
        activate(app.descendants(matching: .any)["radar-task-\(future)"].firstMatch)
        let callout = app.buttons["radar-callout-\(future)"].firstMatch
        XCTAssertTrue(callout.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["task-new"].firstMatch.exists)
        XCTAssertFalse(row.exists)
        activate(callout)
        let page = app.descendants(matching: .any)["later-tasks-scroll"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.isSelected)
        row.assertHittable()
        XCTAssertEqual(row.frame.midY, page.frame.midY, accuracy: page.frame.height * 0.2)
        attachPage("en-light opened from the radar", app)
        app.goBackToTasks()
        XCTAssertTrue(app.buttons["task-new"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(callout.exists)
    }

    private func launch(language: String, dark: Bool, arguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-later", "-planning.radarExpanded", "YES", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_US" : "zh_CN",
        ] + arguments
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
    }

    private func createTaskDueTomorrow(_ title: String, in app: XCUIApplication) {
        app.openFullNewTaskForm()
        let field = app.descendants(matching: .any)["task-detail-title"].firstMatch
        activate(field)
        field.typeText(title)
        app.choose("Tomorrow", "明天")
        activate(app.buttons["task-detail-save"].firstMatch)
    }

    private func details(titled title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                                         "task-details-", title)).firstMatch
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 5), "Missing \(element)")
        #if os(macOS)
        element.assertHittable()
        element.click()
        #else
        element.tap()
        #endif
    }
}
#endif
