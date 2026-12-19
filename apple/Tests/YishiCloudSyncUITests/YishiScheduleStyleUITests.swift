import CoreGraphics
import XCTest

@MainActor
final class YishiScheduleStyleUITests: XCTestCase {
    func testNowMarkerAtFourMinutesPastTheHour() throws {
        let app = launch("--demo-schedule-marker-overlap")
        let reading = app.buttons["schedule-event-marker-overlap"].firstMatch
        let now = app.descendants(matching: .any)["schedule-now-line"].firstMatch
        XCTAssertTrue(reading.waitForExistence(timeout: 5))
        XCTAssertTrue(now.waitForExistence(timeout: 5))
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in reading.isHittable }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed)
        capture("Now marker beside Reading", app)
        let markerOverEvent = try hasMarkerInk(in: reading.frame, nearY: now.frame.midY, app: app)
        let hourLabels = app.descendants(matching: .any).matching(identifier: "schedule-hour-19")
        continueAfterFailure = true
        XCTAssertFalse(
            hourLabels.allElementsBoundByIndex.contains { $0.frame.intersects(now.frame) },
            "The current-time label overlaps the 7 pm label."
        )
        XCTAssertFalse(markerOverEvent, "The current-time line is visible inside the Reading block.")
    }

    #if os(macOS)
    func testTodayStaysBetweenDayArrows() {
        let app = launch(dark: false)
        let previous = app.buttons["schedule-previous"].firstMatch
        let next = app.buttons["schedule-next"].firstMatch
        let today = app.buttons["schedule-today"].firstMatch
        let date = app.buttons["schedule-date"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertFalse(today.exists)
        XCTAssertLessThan(previous.frame.maxX, next.frame.maxX)
        XCTAssertLessThan(next.frame.maxX, date.frame.midX)

        XCTContext.runActivity(named: "Schedule Today moves between the day arrows") { _ in
            next.click()
            XCTAssertTrue(today.waitForExistence(timeout: 4))
            XCTAssertLessThan(previous.frame.midX, today.frame.midX)
            XCTAssertLessThan(today.frame.midX, next.frame.midX)
            XCTAssertLessThan(next.frame.maxX, date.frame.midX)
            capture("Mac Schedule Tomorrow", app)
            previous.click()
            XCTAssertTrue(today.waitForNonExistence(timeout: 4))
            next.click()
            XCTAssertTrue(today.waitForExistence(timeout: 4))
            today.click()
            XCTAssertTrue(today.waitForNonExistence(timeout: 4))
            capture("Mac Schedule Today", app)
        }
    }

    func testScheduleInspectorToggleIsScopedToSchedule() {
        let app = launch("--demo-schedule-marker-overlap")
        let toggle = app.buttons["schedule-breakdown-open"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let tasks = app.descendants(matching: .any)["sidebar-tasks"].firstMatch
        tasks.click()
        XCTAssertTrue(app.descendants(matching: .any)["task-new"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(toggle.waitForNonExistence(timeout: 4))
    }

    func testSidebarKeepsKeyboardFocusAcrossSchedule() {
        let app = launch("--demo-schedule-marker-overlap")
        let tasks = app.descendants(matching: .any)["task-new"].firstMatch
        let schedule = app.buttons["schedule-date"].firstMatch
        app.taskSidebarRow.click()
        XCTAssertTrue(tasks.waitForExistence(timeout: 5))

        app.typeKey(XCUIKeyboardKey.upArrow.rawValue, modifierFlags: [])
        XCTAssertTrue(schedule.waitForExistence(timeout: 5), "Up Arrow should select Schedule.")
        app.typeKey(XCUIKeyboardKey.downArrow.rawValue, modifierFlags: [])
        XCTAssertTrue(tasks.waitForExistence(timeout: 5), "Down Arrow should still select Tasks.")
    }
    #else
    func testTitleCenteredEnglishLight() { assertCenteredHeaders(language: "en", dark: false) }
    func testTitleCenteredEnglishDark() { assertCenteredHeaders(language: "en", dark: true) }
    func testTitleCenteredChineseLight() { assertCenteredHeaders(language: "zh-Hans", dark: false) }
    func testTitleCenteredChineseDark() { assertCenteredHeaders(language: "zh-Hans", dark: true) }

    private func assertCenteredHeaders(language: String, dark: Bool) {
        let app = launch(language: language, dark: dark)
        let title = app.buttons["schedule-date"].firstMatch
        let today = app.buttons["schedule-today"].firstMatch
        let breakdown = app.buttons["schedule-breakdown-open"].firstMatch
        let timeline = app.scrollViews["schedule-scroll"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertEqual(title.label, language == "en" ? "Schedule" : "日程")
        continueAfterFailure = true

        func assertHeader(_ name: String, showsToday: Bool) {
            XCTAssertEqual(today.exists, showsToday, name)
            XCTAssertTrue(breakdown.isHittable, name)
            capture("Centered header \(name)", app)
            let bar = app.navigationBars.firstMatch.frame
            XCTAssertEqual(bar.midX, app.frame.midX, accuracy: 0.5)
            XCTAssertEqual(title.frame.midX, bar.midX, accuracy: 0.5, "\(name) title is off center in \(language).")
        }

        assertHeader("Today", showsToday: false)
        timeline.swipeRight(velocity: .fast)
        XCTAssertTrue(today.waitForExistence(timeout: 4))
        assertHeader("Yesterday", showsToday: true)
        today.tap()
        XCTAssertTrue(today.waitForNonExistence(timeout: 4))
        timeline.swipeLeft(velocity: .fast)
        XCTAssertTrue(today.waitForExistence(timeout: 4))
        assertHeader("Tomorrow", showsToday: true)
        timeline.swipeRight(velocity: .fast)
        XCTAssertTrue(today.waitForNonExistence(timeout: 4))
        assertHeader("Swiped back to Today", showsToday: false)
        timeline.swipeLeft(velocity: .fast)
        XCTAssertTrue(today.waitForExistence(timeout: 4))
        today.tap()
        XCTAssertTrue(today.waitForNonExistence(timeout: 4))
        assertHeader("Tapped Today", showsToday: false)
    }

    func testSystemCalendarEventIsReadOnly() {
        let app = launch("--demo-schedule-system-event")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow Full Access"].firstMatch
        if allow.waitForExistence(timeout: 4) { allow.tap() }
        let event = app.buttons["Schedule Event Fixture"].firstMatch
        XCTAssertTrue(event.waitForExistence(timeout: 8))
        event.tap()
        let title = app.staticTexts["schedule-event-detail"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Schedule Event Fixture")
        let location = app.descendants(matching: .any)["schedule-event-location"].firstMatch
        XCTAssertTrue(location.waitForExistence(timeout: 5))
        XCTAssertEqual(location.value as? String, "100 Demo Street")
        XCTAssertTrue(app.descendants(matching: .any)["schedule-event-repeat"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["schedule-event-notes"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Edit"].exists)
        XCTAssertFalse(app.buttons["Delete Event"].exists)
        XCTAssertFalse(app.buttons["alert-cell"].exists)
        XCTAssertFalse(app.buttons["second-alert-cell"].exists)
        capture("Read-only detail for a simulator Calendar event", app)

        let openCalendar = app.buttons["schedule-open-calendar"].firstMatch
        XCTAssertTrue(openCalendar.exists)
        openCalendar.tap()
        let calendar = XCUIApplication(bundleIdentifier: "com.apple.mobilecal")
        XCTAssertTrue(calendar.wait(for: .runningForeground, timeout: 6))
    }
    #endif

    private func hasMarkerInk(in event: CGRect, nearY y: CGFloat, app: XCUIApplication) throws -> Bool {
        #if os(macOS)
        let surface = app.mainTestWindow
        let image = try XCTUnwrap(surface.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #else
        let surface = app
        let image = try XCTUnwrap(surface.screenshot().image.cgImage)
        #endif
        let frame = surface.frame
        let scale = CGFloat(image.width) / frame.width
        let band = CGRect(x: event.midX, y: y - 2, width: event.width / 3, height: 4)
            .intersection(event.insetBy(dx: 2, dy: 1))
        XCTAssertFalse(band.isNull)
        let pixels = CGRect(
            x: (band.minX - frame.minX) * scale, y: (band.minY - frame.minY) * scale,
            width: band.width * scale, height: band.height * scale
        ).integral
        let crop = try XCTUnwrap(image.cropping(to: pixels))
        let bitmap = try XCTUnwrap(CGContext(
            data: nil, width: crop.width, height: crop.height, bitsPerComponent: 8, bytesPerRow: crop.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        bitmap.draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
        let data = try XCTUnwrap(bitmap.data).assumingMemoryBound(to: UInt8.self)
        let count = crop.width * crop.height
        let redPixels = (0..<count).filter { index in
            let offset = index * 4
            let red = Int(data[offset])
            return red - Int(data[offset + 1]) > 35 && red - Int(data[offset + 2]) > 35
        }.count
        return redPixels > count / 10
    }

    private func launch(_ fixture: String? = nil, language: String = "en", dark: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-schedule", "--demo-tab=schedule", "--demo-no-live-activity",
            dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN"
        ]
        if let fixture { app.launchArguments.append(fixture) }
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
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
