#if os(iOS)
import XCTest

/// Opens a made-up data file with one record this version cannot read, through the normal launch path.
@MainActor
final class YishiDataRecoveryUITests: XCTestCase {
    func testOneUnreadableRecordLeavesTheOtherTasksInPlace() {
        continueAfterFailure = false
        let file = """
        {"tasks":[\(task("Water the plants", 1)),\(task("Book the dentist", 2))],
        "queues":[{"id":"\(id(3))","name":"Books","accent":"violet","cadence":{"daily":{"targetMinutes":30}},
        "createdAt":"2026-12-01T09:00:00Z","items":[]}],
        "sessions":[],"selectedPresetMinutes":25,"hiddenCalendarIDs":[]}
        """
        var app = launch(["YISHI_TEST_STORE": file])
        capture("First launch", app)
        XCTAssertTrue(row(1, app).waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(row(2, app).exists)

        app.buttons["task-new"].firstMatch.tap()
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        app.typeText("Call the bank")
        app.buttons["task-detail-save"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Call the bank"].firstMatch.waitForExistence(timeout: 5))
        app.terminate()

        app = launch([:])
        capture("Next launch", app)
        XCTAssertTrue(row(1, app).waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(row(2, app).exists)
        XCTAssertTrue(app.staticTexts["Call the bank"].firstMatch.exists)
    }

    private func id(_ number: Int) -> String { "00000000-0000-4000-8000-00000000000\(number)" }

    private func task(_ title: String, _ number: Int) -> String {
        #"{"id":"\#(id(number))","title":"\#(title)","createdAt":"2026-12-01T09:00:00Z"}"#
    }

    private func row(_ number: Int, _ app: XCUIApplication) -> XCUIElement {
        app.buttons["task-details-\(id(number))"].firstMatch
    }

    private func launch(_ environment: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "--demo-no-live-activity"]
        app.launchEnvironment = environment
        app.launch()
        XCTAssertTrue(app.buttons["task-new"].firstMatch.waitForExistence(timeout: 10))
        return app
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
