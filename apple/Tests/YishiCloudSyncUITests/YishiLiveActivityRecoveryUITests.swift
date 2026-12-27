#if os(iOS)
import XCTest

/// What happens to the Live Activity when the system or the person removes it while the timer goes on.
@MainActor
final class YishiLiveActivityRecoveryUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testIslandReturnsWhenLiveActivitiesAreSwitchedOnAgain() {
        let app = launch(keepsCounting: true)
        let control = { (name: String) in app.buttons["focus-control-\(name)"] }
        tap(control("play.fill"))
        for phase in ["running", "paused", "overtime"] {
            if phase == "paused" { tap(control("pause.fill")) }
            if phase == "overtime" {
                tap(control("play.fill"))
                XCTAssertTrue(control("cup.and.saucer").waitForExistence(timeout: 70), app.debugDescription)
            }
            goHome()
            XCTAssertTrue(island.waitForExistence(timeout: 12), "\(phase): no island before the switch")
            // The question on the first activity must be answered before the switch keeps its value.
            if phase == "running" { allowOnLockScreen() }

            setLiveActivities(false)
            goHome()
            XCTAssertTrue(island.waitForNonExistence(timeout: 8), "\(phase): the island must go when switched off")
            setLiveActivities(true)
            reopen(app)
            goHome()
            XCTAssertTrue(island.waitForExistence(timeout: 12), "\(phase): the same timer must get its island back")
            capture("Island back \(phase)")
            reopen(app)
        }
    }

    func testDismissedActivityStaysHiddenForTheSameTimer() {
        let storedID = UUID().uuidString
        let app = launch(storedID: storedID)
        tap(app.buttons["focus-control-play.fill"])
        goHome()
        XCTAssertTrue(island.waitForExistence(timeout: 12))
        allowOnLockScreen()
        clearFromLockScreen()
        goHome()
        XCTAssertTrue(island.waitForNonExistence(timeout: 8), "The person removed the activity")

        reopen(app)
        goHome()
        XCTAssertFalse(island.waitForExistence(timeout: 5), "Opening the app must not bring it back")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].waitForExistence(timeout: 8), "The timer still runs")
        goHome()
        XCTAssertFalse(island.waitForExistence(timeout: 5), "A relaunch must not bring it back")
        capture("Island hidden after dismissal")

        reopen(app)
        tap(app.buttons["focus-control-stop.fill"])
        XCTAssertTrue(app.buttons["task-new"].waitForExistence(timeout: 8))
        tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "task-timer-")).firstMatch)
        tap(app.buttons["focus-control-play.fill"])
        goHome()
        XCTAssertTrue(island.waitForExistence(timeout: 12), "A new timer has its own island")
        capture("Island of the next timer")
    }

    func testSwipedIslandReturnsAfterARelaunch() {
        let app = launch(storedID: UUID().uuidString)
        tap(app.buttons["focus-control-play.fill"])
        goHome()
        XCTAssertTrue(island.waitForExistence(timeout: 12))
        allowOnLockScreen()
        goHome()
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.032)).press(
            forDuration: 0.02, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.032)),
            withVelocity: .fast, thenHoldForDuration: 0
        )
        XCTAssertTrue(island.waitForNonExistence(timeout: 5), "The swipe must hide the island")
        showLockScreen()
        capture("Card stays after the swipe")
        goHome()
        reopen(app)
        goHome()
        XCTAssertFalse(island.waitForExistence(timeout: 5), "Only coming to the front changes nothing")
        capture("Island hidden by the swipe")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].waitForExistence(timeout: 8), "The timer still runs")
        goHome()
        XCTAssertTrue(island.waitForExistence(timeout: 12), "A relaunch brings the island back")
        capture("Island back after a relaunch")
    }

    private var island: XCUIElement {
        springboard.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier CONTAINS %@",
            "jindo-container-view:", "client-identifier:com.apple.chrono.WidgetRenderer-Activities"
        )).firstMatch
    }

    private var lockScreenCard: XCUIElement {
        springboard.descendants(matching: .any)["focus-activity-lock-screen"].firstMatch
    }

    private func launch(keepsCounting: Bool = false, storedID: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--demo-settings", "--demo-task-first-today", "--demo-light", "--demo-live-activity", "--demo-tab=focus",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_AU",
        ] + (keepsCounting ? ["--demo-settings-short", "--demo-keep-counting"] : [])
        app.launchEnvironment["YISHI_STORED_DEMO_ID"] = storedID
        app.launch()
        XCTAssertTrue(app.buttons["collapse-timer"].waitForExistence(timeout: 8), app.debugDescription)
        return app
    }

    private func goHome() {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 5))
    }

    private func reopen(_ app: XCUIApplication) {
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        XCTAssertTrue(app.buttons["collapse-timer"].waitForExistence(timeout: 5), app.debugDescription)
        // A tap during the zoom back from the Home Screen is lost.
        Thread.sleep(forTimeInterval: 1)
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 6), element.debugDescription)
        element.tap()
    }

    private func setLiveActivities(_ isOn: Bool) {
        settings.terminate()
        settings.launch()
        let appName = "Next"
        for label in ["Apps", appName] {
            let row = settings.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
            for _ in 0..<8 where !(row.exists && row.isHittable) { settings.swipeUp() }
            tap(row)
        }
        let toggle = settings.switches.matching(NSPredicate(format: "label CONTAINS %@", "Live Activities")).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), settings.debugDescription)
        XCTAssertEqual(toggle.value as? String, isOn ? "0" : "1")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", isOn ? "1" : "0"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
    }

    private func showLockScreen() {
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.17, dy: 0.003))
        top.press(forDuration: 0.05, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.17, dy: 0.74)))
        XCTAssertTrue(lockScreenCard.waitForExistence(timeout: 10), springboard.debugDescription)
    }

    private func allowOnLockScreen() {
        showLockScreen()
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "Always Allow"])).firstMatch
        if allow.waitForExistence(timeout: 3) {
            allow.tap()
            XCTAssertTrue(allow.waitForNonExistence(timeout: 5))
        }
    }

    private func clearFromLockScreen() {
        let frame = lockScreenCard.frame
        let origin = springboard.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: frame.maxX - 60, dy: frame.midY)).press(
            forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: 5, dy: frame.midY)),
            withVelocity: .fast, thenHoldForDuration: 0
        )
        let clear = springboard.buttons["Clear"].firstMatch
        if clear.waitForExistence(timeout: 2) { clear.tap() }
        XCTAssertTrue(lockScreenCard.waitForNonExistence(timeout: 5), springboard.debugDescription)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
