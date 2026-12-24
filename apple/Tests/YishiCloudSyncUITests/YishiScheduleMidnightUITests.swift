import XCTest

/// A block from 23:50 to 0:15 is a partial dot on the day it starts and one completed dot on the day it ends.
@MainActor
final class YishiScheduleMidnightUITests: XCTestCase {
    private static let taskRow = "schedule-task-33333333-3333-3333-3333-333333333333"

    func testSessionAcrossMidnightCountsOnTheDayItEnds() {
        continueAfterFailure = false
        for (language, dark) in [("en", false), ("en", true), ("zh-Hans", false), ("zh-Hans", true)] {
            let locale = Locale(identifier: language == "en" ? "en_AU" : "zh_CN")
            let app = XCUIApplication()
            app.launchArguments = [
                "--seed-demo", "--demo-schedule", "--demo-schedule-midnight", "--demo-tab=schedule",
                "--demo-no-live-activity", dark ? "--demo-dark" : "--demo-light",
                "-AppleLanguages", "(\(language))", "-AppleLocale", locale.identifier
            ]
            #if os(macOS)
            app.launchMacUITest()
            #else
            app.launch()
            #endif
            let name = "\(language) \(dark ? "dark" : "light")"
            let row = element(Self.taskRow, in: app)

            showBreakdown(row, in: app)
            XCTAssertTrue(row.label.contains(minutes(15, locale)), row.label)
            capture("Midnight session on the day it ends \(name)", app)
            closeBreakdown(in: app)

            previousDay(in: app)
            showBreakdown(row, in: app)
            let started = NSPredicate { _, _ in row.exists && row.label.contains(self.minutes(10, locale)) }
            XCTAssertEqual(
                XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: started, object: nil)], timeout: 5), .completed,
                row.label
            )
            capture("Midnight session on the day it starts \(name)", app)
            app.terminate()
        }
    }

    private func minutes(_ count: Int, _ locale: Locale) -> String {
        Duration.seconds(count * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale))
    }

    private func showBreakdown(_ row: XCUIElement, in app: XCUIApplication) {
        #if os(iOS)
        activate(element("schedule-breakdown-open", in: app))
        #endif
        XCTAssertTrue(row.waitForExistence(timeout: 8), app.debugDescription)
    }

    private func closeBreakdown(in app: XCUIApplication) {
        #if os(iOS)
        activate(app.buttons["schedule-breakdown-done"].firstMatch)
        #endif
    }

    private func previousDay(in app: XCUIApplication) {
        let today = scheduleDate(in: app)
        #if os(macOS)
        activate(element("schedule-previous", in: app))
        #else
        let timeline = app.scrollViews["schedule-scroll"].firstMatch
        XCTAssertTrue(timeline.waitForExistence(timeout: 5))
        let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.17, dy: 0.63))
        let end = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.83, dy: 0.63))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        #endif
        waitForScheduleDate(in: app, toLeave: today)
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.debugDescription)
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        #if os(macOS)
        let screenshot = app.mainTestWindow.screenshot()
        #else
        let screenshot = app.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
