#if os(iOS)
import XCTest

/// Exercises a signed Dev installation after the Mac has synced the named fixtures.
@MainActor
final class YishiCloudSyncUITests: XCTestCase {
    private let task = "CloudKit E2E 1211"
    private let edited = "CloudKit E2E Edited 1211"
    private let offline = "CloudKit E2E Offline 1211"
    private let queue = "CloudKit E2E Queue 1211"

    func testEditTask() {
        let app = launchPlanning()
        let row = activeTaskButton(task, in: app)
        row.coordinate(withNormalizedOffset: CGVector(dx: 2.4, dy: 0.5)).press(forDuration: 1)
        tap(app.buttons["编辑任务"])
        let title = app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: task.count) + edited)
        tap(app.buttons["保存"])
        XCTAssertTrue(app.buttons["标记完成 \(edited)"].waitForExistence(timeout: 10))
    }

    func testAddAndReorderQueueItem() {
        let app = launchPlanning()
        tap(app.tabBars.buttons["队列"])
        tap(app.buttons["查看 \(queue) 完整队列"])
        let added = queueItem("CloudKit E2E Phone", in: app)
        if !added.exists {
            let field = app.textFields["条目标题"]
            show(field, in: app)
            field.tap()
            field.typeText("CloudKit E2E Phone")
            tap(app.buttons["添加到队列"])
            XCTAssertTrue(added.waitForExistence(timeout: 10))
        }
        let second = queueItem("CloudKit E2E Second", in: app)
        let first = queueItem("CloudKit E2E First", in: app)
        show(second, in: app)
        XCTAssertTrue(first.exists && second.exists)
        if first.frame.midY < second.frame.midY {
            let start = second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let destination = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
            start.press(forDuration: 0.65, thenDragTo: destination)
        }
        XCTAssertLessThan(second.frame.midY, first.frame.midY)
    }

    func testCompleteEditedTask() {
        var app = launchPlanning()
        if !app.buttons["标记完成 \(edited)"].exists {
            _ = completedTask(in: app)
            tap(app.buttons["恢复任务 \(edited)"])
            app = launchPlanning()
        }
        let row = activeTaskButton(edited, in: app)
        row.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 10))
        XCTAssertTrue(completedTask(in: app).exists)
    }

    func testDeleteCompletedTask() {
        let app = launchPlanning()
        let completed = completedTask(in: app)
        completed.press(forDuration: 1)
        tap(app.buttons["删除"])
        XCTAssertTrue(completed.waitForNonExistence(timeout: 10))
    }

    private func completedTask(in app: XCUIApplication) -> XCUIElement {
        let section = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "已完成任务，共")).firstMatch
        show(section, in: app)
        let completed = app.staticTexts[edited].firstMatch
        if !completed.exists { tap(section) }
        show(completed, in: app)
        return completed
    }

    func testDeleteWhileOffline() {
        let app = launchPlanning(paused: true)
        let row = activeTaskButton(offline, in: app)
        row.coordinate(withNormalizedOffset: CGVector(dx: 2.4, dy: 0.5)).press(forDuration: 1)
        tap(app.buttons["删除"])
        XCTAssertTrue(row.waitForNonExistence(timeout: 10))
    }

    func testCreateBackgroundProbe() {
        createBackgroundProbe("CloudKit E2E Background 1211")
    }

    func testCreateFollowUpBackgroundProbe() {
        createBackgroundProbe("CloudKit E2E Background Follow-up 1211")
    }

    private func createBackgroundProbe(_ name: String) {
        let app = launchPlanning()
        tap(app.buttons["新建任务"])
        let title = app.textFields.firstMatch
        tap(title)
        title.typeText(name)
        tap(app.buttons["加入雷达"])
        XCTAssertTrue(app.buttons["标记完成 \(name)"].waitForExistence(timeout: 10))
    }

    private func launchPlanning(paused: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.yepengfan.yishi.dev")
        app.launchArguments = paused ? ["--pause-cloud-sync"] : []
        app.launch()
        return app
    }

    private func activeTaskButton(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let button = app.buttons["标记完成 \(name)"]
        show(button, in: app)
        return button
    }

    private func queueItem(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "queue-item-details-", title
        )).firstMatch
    }

    private func show(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<7 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.exists && element.isHittable, "Could not show \(element)")
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Could not find \(element)")
        element.tap()
    }
}
#endif
