#if DEBUG
import XCTest

/// Leaving an editor with changes, and undoing a deletion, as a person meets them.
@MainActor
final class YishiUnsavedChangesUITests: XCTestCase {
    private let report = "11111111-1111-1111-1111-111111111111"
    private let other = "22222222-2222-2222-2222-222222222222"
    private let queueItem = "B1000002-0000-0000-0000-000000000002"

    override func setUp() async throws { continueAfterFailure = false }

    #if os(iOS)
    func testLeavingAChangedTaskAsksAndADeletionCanBeUndone() {
        let app = launch(["--demo-tab=tasks"])
        let row = app.buttons["task-details-\(report)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        row.tap()
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        app.buttons["task-detail-cancel"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "A form without changes must close at once")

        row.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        title.typeText(" draft")
        pullDownSheet(in: app)
        answer("Keep Editing", in: app)
        XCTAssertTrue((title.value as? String)?.contains("draft") == true, app.debugDescription)
        app.buttons["task-detail-cancel"].firstMatch.tap()
        answer("Save", in: app)
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("draft"), row.label)

        row.tap()
        let delete = app.buttons["task-detail-delete"].firstMatch
        for _ in 0..<6 where !delete.isHittable { app.swipeUp() }
        delete.tap()
        app.buttons["task-deletion-undo"].pressCompletionUndo()
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
    }

    func testAQueueItemDeletedByAFullSwipeComesBackToItsPlace() {
        let app = launch(["--demo-tab=queue", "--demo-open-queue-detail"])
        let item = app.descendants(matching: .any)["queue-item-details-\(queueItem)"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), app.debugDescription)
        let place = item.frame
        let start = item.coordinate(withNormalizedOffset: CGVector(dx: 0.86, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: place.midY / app.frame.height))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
        app.buttons["queue-item-deletion-undo"].pressCompletionUndo()
        XCTAssertTrue(item.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(item.frame.minY, place.minY, accuracy: 1)
    }

    private func pullDownSheet(in app: XCUIApplication) {
        let title = app.navigationBars["Edit Task"].firstMatch
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)),
            withVelocity: .fast, thenHoldForDuration: 0
        )
    }
    #else
    func testLeavingAChangedTaskAsksAndCommandZUndoesADeletion() {
        let app = launch(["--demo-tab=tasks"])
        let row = app.buttons["task-details-\(report)"].firstMatch
        let otherRow = app.buttons["task-details-\(other)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        row.click()
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.click()
        app.typeKey(.rightArrow, modifierFlags: .command)
        title.typeText(" draft")
        otherRow.click()
        answer("Keep Editing", in: app)
        XCTAssertTrue((title.value as? String)?.contains("draft") == true, app.debugDescription)
        app.typeKey("w", modifierFlags: .command)
        answer("Keep Editing", in: app)
        XCTAssertTrue(app.mainTestWindow.exists)

        // Without a title nothing can be saved, and Return must not throw the changes away.
        title.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeKey(.delete, modifierFlags: [])
        otherRow.click()
        let question = app.staticTexts["Save your changes?"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5), app.debugDescription)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertFalse(question.waitForNonExistence(timeout: 1), "Return must not discard")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        title.click()
        title.typeText("Report draft")
        otherRow.click()
        answer("Save", in: app)
        let shows = NSPredicate { _, _ in title.exists && (title.value as? String)?.contains("draft") == false }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shows, object: nil)], timeout: 5), .completed)
        XCTAssertTrue(row.label.contains("draft"), row.label)

        let delete = app.buttons["task-detail-delete"].firstMatch
        let form = app.descendants(matching: .any)["task-detail-form"].firstMatch
        form.scroll(byDeltaX: 0, deltaY: -form.frame.height)
        delete.click()
        XCTAssertTrue(app.buttons["task-deletion-undo"].waitForExistence(timeout: 2), app.debugDescription)
        XCTAssertFalse(otherRow.exists)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(otherRow.waitForExistence(timeout: 5), app.debugDescription)
    }
    #endif

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-task-first-today", "--demo-light", "-AppleLanguages", "(en)", "-AppleLocale", "en_AU",
        ] + arguments
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launchArguments.append("--demo-no-live-activity")
        app.launch()
        #endif
        return app
    }

    private func answer(_ label: String, in app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["Save your changes?"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        let identifier = label == "Save" ? "leave-editor-save" : "leave-editor-keep"
        let button = app.buttons.matching(NSPredicate(format: "identifier == %@", identifier)).firstMatch
        let shown = button.exists ? button : app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        #if os(macOS)
        shown.click()
        #else
        shown.tap()
        #endif
        XCTAssertTrue(app.staticTexts["Save your changes?"].firstMatch.waitForNonExistence(timeout: 5))
    }
}
#endif
