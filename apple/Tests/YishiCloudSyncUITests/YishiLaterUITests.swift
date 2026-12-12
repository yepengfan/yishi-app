import XCTest

#if DEBUG
@MainActor
final class YishiLaterUITests: XCTestCase {
    private let repeating = "11111111-1111-1111-1111-111111111111"
    private let future = "22222222-2222-2222-2222-222222222222"

    func testFutureTaskFlow() {
        let app = launch(language: "en", dark: false, clockControl: true)
        let original = app.buttons["task-details-\(repeating)"]
        let futureRow = app.buttons["task-details-\(future)"]
        let later = disclosure(in: app)
        XCTAssertTrue(later.waitForExistence(timeout: 5))
        XCTAssertFalse(futureRow.exists, "The initial Later section should be folded.")
        let radar = app.descendants(matching: .any)["radar-task-\(future)"].firstMatch
        activate(radar)
        XCTAssertTrue(futureRow.waitForExistence(timeout: 5))
        XCTAssertTrue(futureRow.isHittable && futureRow.isSelected)
        toggleDisclosure(later)
        XCTAssertTrue(futureRow.waitForNonExistence(timeout: 5))
        activate(radar)
        XCTAssertTrue(futureRow.waitForExistence(timeout: 5))
        XCTAssertTrue(futureRow.isHittable && futureRow.isSelected)
        toggleDisclosure(later)
        XCTAssertTrue(futureRow.waitForNonExistence(timeout: 5))

        let title = "Tomorrow's report"
        createTaskDueTomorrow(title, in: app)
        let created = details(titled: title, in: app)
        let highlight = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "recently updated")).firstMatch
        XCTAssertTrue(highlight.exists || highlight.waitForExistence(timeout: 2))
        XCTAssertFalse(created.exists)
        #if os(macOS)
        app.activate()
        XCTAssertTrue(highlight.waitForNonExistence(timeout: 5))
        #endif
        toggleDisclosure(disclosure(in: app))
        XCTAssertTrue(created.waitForExistence(timeout: 5))
        XCTAssertTrue(futureRow.exists)

        let recurringTitle = "Finalize DynamoDB single-table design"
        let successor = details(titled: recurringTitle, in: app)
        let complete = app.buttons["task-complete-\(repeating)"]
        let undo = app.buttons["task-completion-undo"]
        makeVisible(complete, in: app, towardTop: true)
        activate(complete)
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        activate(undo)
        XCTAssertTrue(original.waitForExistence(timeout: 3))
        activate(complete)
        XCTAssertTrue(successor.waitForExistence(timeout: 5))
        XCTAssertNotEqual(successor.identifier, "task-details-\(repeating)")

        makeVisible(later, in: app)
        toggleDisclosure(later)
        XCTAssertTrue(successor.waitForNonExistence(timeout: 5))
        XCTAssertFalse(created.exists)
        activate(app.buttons["task-test-advance-day"].firstMatch)
        XCTAssertTrue(successor.waitForExistence(timeout: 5), "The successor should return at midnight, before its due time.")
        XCTAssertTrue(created.exists)
        XCTAssertFalse(futureRow.exists)
    }

    func testEnglishLight() { captureLater(language: "en", dark: false) }
    func testEnglishDark() { captureLater(language: "en", dark: true) }
    func testChineseLight() { captureLater(language: "zh-Hans", dark: false) }
    func testChineseDark() { captureLater(language: "zh-Hans", dark: true) }

    func testRadarScrollsToTheSelectedRowInLongLaterSection() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-later-long-list"])
        let radar = app.descendants(matching: .any)["radar-task-\(future)"].firstMatch
        let row = app.buttons["task-details-\(future)"]
        XCTAssertFalse(row.exists)
        activate(radar)
        let visible = NSPredicate { _, _ in row.exists && row.isHittable && row.isSelected }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: visible, object: nil)], timeout: 5)
        if result != .completed { attachScreenshot("radar-scroll-failure", app: app) }
        XCTAssertEqual(result, .completed, row.exists ? "Selected: \(row.isSelected); frame: \(row.frame)" : "Row missing")
    }

    private func captureLater(language: String, dark: Bool) {
        let app = launch(language: language, dark: dark)
        let header = disclosure(in: app)
        let futureRow = app.buttons["task-details-\(future)"]
        let label = language == "en" ? "Later · 1" : "稍后 · 1 项"
        makeVisible(header, in: app)
        XCTAssertEqual(header.label, label)
        #if os(macOS)
        let completedLabel = language == "en" ? "Completed · 1" : "已完成 · 1 项"
        let completed = app.disclosureTriangles.matching(NSPredicate(format: "label == %@", completedLabel)).firstMatch
        XCTAssertTrue(completed.exists, "Completed and Later should use the same native disclosure control.")
        XCTAssertEqual(completed.frame.minX, header.frame.minX, accuracy: 1)
        #endif
        XCTAssertFalse(futureRow.exists)
        attachScreenshot("\(language)-\(dark ? "dark" : "light")-folded", app: app)
        toggleDisclosure(header)
        makeVisible(futureRow, in: app)

        app.terminate()
        app.launchArguments.removeAll { $0 == "--demo-later-reset" }
        app.launch()
        placeWindow(in: app)
        makeVisible(futureRow, in: app)
        attachScreenshot("\(language)-\(dark ? "dark" : "light")-expanded", app: app)
    }

    private func launch(
        language: String, dark: Bool, clockControl: Bool = false, arguments: [String] = []
    ) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-later", "--demo-later-reset", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ] + arguments
        if clockControl { app.launchArguments.append("--demo-later-clock-control") }
        app.launch()
        placeWindow(in: app)
        return app
    }

    private func placeWindow(in app: XCUIApplication) {
        #if os(macOS)
        let window = app.windows.firstMatch
        let frame = window.frame
        if frame.minX > 250 || frame.minY > 250 {
            let titleBar = window.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.03))
            let destination = titleBar.withOffset(CGVector(dx: 80 - frame.minX, dy: 80 - frame.minY))
            titleBar.click(forDuration: 0.1, thenDragTo: destination)
        }
        #endif
    }

    private func createTaskDueTomorrow(_ title: String, in app: XCUIApplication) {
        activate(app.buttons["task-new"].firstMatch)
        let field = app.descendants(matching: .any)["task-detail-title"].firstMatch
        activate(field)
        field.typeText(title)
        let due = app.descendants(matching: .any)["task-due-toggle"].firstMatch
        makeVisible(due, in: app)
        #if os(iOS)
        due.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        #else
        activate(due)
        #endif
        XCTAssertTrue(app.descendants(matching: .any)["task-due-date"].firstMatch.exists)
        let save = app.buttons["task-detail-save"].firstMatch
        activate(save)
    }

    private func disclosure(in app: XCUIApplication) -> XCUIElement {
        let label = NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "Later · ", "稍后 · ")
        #if os(macOS)
        return app.disclosureTriangles.matching(label).firstMatch
        #else
        return app.buttons.matching(label).firstMatch
        #endif
    }

    private func toggleDisclosure(_ element: XCUIElement) {
        XCTAssertTrue(element.exists)
        #if os(macOS)
        element.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 26, dy: 6)).click()
        #else
        element.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 20, dy: 16)).tap()
        #endif
    }

    private func details(titled title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                                         "task-details-", title)).firstMatch
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 5), "Missing \(element)")
        #if os(macOS)
        XCTAssertTrue(element.isHittable, "Unable to click \(element)")
        element.click()
        #else
        element.tap()
        #endif
    }

    private func makeVisible(_ element: XCUIElement, in app: XCUIApplication, towardTop: Bool = false) {
        if element.exists && element.isHittable { return }
        #if os(macOS)
        let scroll = app.scrollViews["task-planning-scroll"].firstMatch
        if scroll.exists { scroll.scroll(byDeltaX: 0, deltaY: towardTop ? 380 : -380) }
        #else
        let form = app.collectionViews["task-detail-form"].firstMatch
        let list = app.scrollViews["task-planning-scroll"].firstMatch
        let scroll = form.exists && form.isHittable ? form : list
        for _ in 0..<4 {
            if towardTop { scroll.swipeDown() } else { scroll.swipeUp() }
            if element.exists && element.isHittable { return }
        }
        #endif
        XCTAssertTrue(element.waitForExistence(timeout: 5) && element.isHittable, "Unable to reach \(element)")
    }

    private func attachScreenshot(_ name: String, app: XCUIApplication) {
        #if os(macOS)
        let screenshot = app.windows.firstMatch.screenshot()
        #else
        let screenshot = app.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
