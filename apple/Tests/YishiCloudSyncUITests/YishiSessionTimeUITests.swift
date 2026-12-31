import XCTest

/// 16:45 with a 50-minute timer that has counted since 13:00.
@MainActor
final class YishiSessionTimeUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testStoppingAForgottenTimerAsksHowMuchToRecord() {
        let app = launch("--demo-tab=focus", chinese: true)
        let rest = app.buttons["focus-control-cup.and.saucer"]
        XCTAssertTrue(rest.waitForExistence(timeout: 8))
        let next = app.buttons["focus-control-play.fill"], stop = app.buttons["focus-control-stop.fill"]
        XCTAssertLessThan(rest.frame.midX, next.frame.midX)
        XCTAssertLessThan(next.frame.midX, stop.frame.midX)
        XCTAssertFalse(app.buttons["focus-control-checkmark"].exists)
        attachPage("01 Timer past its plan", app)

        press(rest)
        let choices = ["record-planned", "record-all", "record-choose-end", "record-cancel"].map { app.buttons[$0].firstMatch }
        for choice in choices { XCTAssertTrue(choice.waitForExistence(timeout: 4), choice.debugDescription) }
        XCTAssertEqual(choices.map(\.frame.midY), choices.map(\.frame.midY).sorted())
        // The question takes its colors from the system, and its text lies on a light area by design.
        attachPage("02 Question", app, allowing: .lightAreas)
        press(choices[3])
        XCTAssertTrue(choices[3].waitForNonExistence(timeout: 4))
        XCTAssertTrue(stop.exists, "Cancel keeps the timer.")

        press(stop)
        press(choices[2])
        let cancel = app.buttons["session-end-cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 4))
        attachPage("03 End time", app, allowing: .lightAreas)
        press(cancel)
        press(choices[2])
        XCTAssertTrue(cancel.waitForExistence(timeout: 4))
        setHourBack(in: app)
        press(app.buttons["session-end-record"].firstMatch)

        XCTAssertTrue(element("task-new", in: app).waitForExistence(timeout: 5), "Stop returns to Tasks.")
        openSchedule(in: app)
        press(app.buttons["schedule-focus-overrun"].firstMatch)
        XCTAssertTrue(app.buttons["session-set-planned"].firstMatch.waitForExistence(timeout: 4))
        XCTAssertTrue(length(in: app).contains("2小时"), length(in: app))
        attachPage("04 Details", app, allowing: .lightAreas)
    }

    func testCorrectingAndDeletingASession() {
        let app = launch("--demo-tab=schedule", "--demo-forgotten-recorded", chinese: false)
        let overrun = app.buttons["schedule-focus-overrun"].firstMatch
        press(overrun)
        XCTAssertTrue(app.buttons["session-delete"].firstMatch.waitForExistence(timeout: 4))
        setHourBackInDetails(in: app)
        XCTAssertTrue(becomesTrue(within: 3) { length(in: app).contains("2") }, length(in: app))
        press(app.buttons["session-set-planned"].firstMatch)
        XCTAssertTrue(becomesTrue(within: 3) { length(in: app).contains("50") }, length(in: app))
        XCTAssertFalse(app.buttons["session-set-planned"].firstMatch.exists)
        press(app.buttons["schedule-detail-done"].firstMatch)

        let undoChange = app.buttons["session-change-undo"].firstMatch
        XCTAssertTrue(undoChange.waitForExistence(timeout: 3))
        attachPage("Changed", app)
        undo(undoChange, in: app)
        XCTAssertTrue(overrun.waitForExistence(timeout: 3), "Undo brings the long session back.")

        press(overrun)
        press(app.buttons["session-delete"].firstMatch)
        let undoDeletion = app.buttons["session-deletion-undo"].firstMatch
        XCTAssertTrue(undoDeletion.waitForExistence(timeout: 3))
        XCTAssertFalse(overrun.exists)
        attachPage("Deleted", app)
        undo(undoDeletion, in: app)
        XCTAssertTrue(overrun.waitForExistence(timeout: 3), "Undo brings the deleted session back.")
    }

    private func launch(_ arguments: String..., chinese: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--seed-demo", "--demo-schedule", "--demo-schedule-forgotten", "--demo-no-live-activity"]
        app.launchArguments += arguments
        app.launchArguments += chinese
            ? ["--demo-dark", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
            : ["--demo-light", "-AppleLanguages", "(en)", "-AppleLocale", "en_AU"]
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
    }

    private func press(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.debugDescription)
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func length(in app: XCUIApplication) -> String {
        let row = element("session-length", in: app)
        return "\(row.label) \(row.value as? String ?? "")"
    }

    private func openSchedule(in app: XCUIApplication) {
        #if os(macOS)
        press(element("sidebar-schedule", in: app))
        #else
        press(app.tabBars.buttons["日程"])
        #endif
    }

    /// The end moves from 16:45 to 15:45.
    private func setHourBack(in app: XCUIApplication) {
        #if os(macOS)
        app.typeKey(.downArrow, modifierFlags: [])
        #else
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "15")
        #endif
        XCTAssertTrue(becomesTrue(within: 3) { length(in: app).contains("2") }, length(in: app))
    }

    private func setHourBackInDetails(in app: XCUIApplication) {
        #if os(macOS)
        app.typeKey(.downArrow, modifierFlags: [])
        #else
        // A press on the page behind the sheet would close the sheet too.
        let row = element("session-length", in: app).frame
        let picker = element("session-end", in: app)
        press(picker.buttons.firstMatch.exists ? picker.buttons.firstMatch : picker)
        let hour = app.pickerWheels.element(boundBy: 0)
        XCTAssertTrue(hour.waitForExistence(timeout: 4), app.debugDescription)
        hour.adjust(toPickerWheelValue: "3")
        XCTAssertTrue(becomesTrue(within: 3) { (hour.value as? String)?.hasPrefix("3") == true })
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: row.midX, dy: row.midY)).tap()
        XCTAssertTrue(hour.waitForNonExistence(timeout: 3))
        #endif
    }

    /// The Mac uses Command-Z, which has to do the same as the button.
    private func undo(_ button: XCUIElement, in app: XCUIApplication) {
        #if os(macOS)
        app.typeKey("z", modifierFlags: .command)
        #else
        button.tap()
        #endif
        XCTAssertTrue(button.waitForNonExistence(timeout: 3))
    }
}
