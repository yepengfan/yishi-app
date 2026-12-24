import CoreGraphics
import XCTest

@MainActor
final class YishiScheduleStyleUITests: XCTestCase {
    func testSummaryHeaderEnglishLight() throws { try verifySummaryHeader(language: "en", dark: false) }
    func testSummaryHeaderEnglishDark() throws { try verifySummaryHeader(language: "en", dark: true) }
    func testSummaryHeaderChineseLight() throws { try verifySummaryHeader(language: "zh-Hans", dark: false) }
    func testSummaryHeaderChineseDark() throws { try verifySummaryHeader(language: "zh-Hans", dark: true) }

    private func verifySummaryHeader(language: String, dark: Bool) throws {
        let app = launch(language: language, dark: dark)
        let scroll = app.scrollViews["schedule-scroll"].firstMatch
        let column = scheduleElement("schedule-calendar-column", app)
        let running = app.buttons["schedule-focus-running"].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        #if os(macOS)
        app.buttons["schedule-breakdown-open"].firstMatch.click()
        #endif
        waitUntilHittable(running)

        let midnight = scheduleElement("schedule-hour-0", app)
        let atTop = NSPredicate { _, _ in
            midnight.exists && column.exists && (0...25).contains(midnight.frame.minY - column.frame.maxY)
        }
        #if os(macOS)
        scroll.scroll(byDeltaX: 0, deltaY: 1200)
        #else
        for _ in 0..<3 where !atTop.evaluate(with: nil) { scroll.swipeDown(velocity: .fast) }
        #endif
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: atTop, object: nil)], timeout: 5),
                       .completed, "Midnight should be directly below the pinned header.")
        let fixture = "\(language)-\(dark ? "dark" : "light")"
        continueAfterFailure = true
        try assertNoGridInSummary("\(fixture)-today-at-top", app, scroll: scroll)

        #if os(macOS)
        let summary = scheduleElement("schedule-calendar-summary", app)
        let target = summary.frame.minY + 12
        let followingHour = scheduleElement("schedule-hour-1", app)
        let distance = midnight.frame.midY - target
        let targetFollowingHour = followingHour.frame.midY - distance
        scroll.scroll(byDeltaX: 0, deltaY: -distance)
        let scrolled = NSPredicate { _, _ in abs(followingHour.frame.midY - targetFollowingHour) < 6 }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: scrolled, object: nil)], timeout: 5),
                       .completed, "The midnight grid line should have scrolled behind the summary.")
        try assertNoGridInSummary("\(fixture)-today-under-summary", app, scroll: scroll)
        app.buttons["schedule-next"].firstMatch.click()
        #else
        let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.83, dy: 0.63))
        let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.17, dy: 0.63))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        #endif

        waitUntilHittable(app.buttons["schedule-event-tomorrow"].firstMatch)
        let firstHour = scheduleElement("schedule-hour-7", app)
        XCTAssertTrue(firstHour.exists)
        let gap = firstHour.frame.minY - column.frame.maxY
        XCTAssertTrue((0...25).contains(gap), "7:00 should land directly below the pinned header. Gap: \(gap).")
        try assertNoGridInSummary("\(fixture)-tomorrow", app, scroll: scroll)
    }

    private func scheduleElement(_ identifier: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func waitUntilHittable(_ element: XCUIElement) {
        let ready = NSPredicate { _, _ in element.exists && element.isHittable }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: nil)], timeout: 5),
                       .completed, element.debugDescription)
    }

    private func assertNoGridInSummary(_ name: String, _ app: XCUIApplication, scroll: XCUIElement) throws {
        #if os(macOS)
        let surface = app.mainTestWindow
        #else
        let surface = app
        #endif
        let summary = scheduleElement("schedule-calendar-summary", app)
        XCTAssertTrue(summary.exists)
        let screenshot = surface.screenshot()
        attach(name, screenshot)
        #if os(macOS)
        let image = try XCTUnwrap(screenshot.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #else
        let image = try XCTUnwrap(screenshot.image.cgImage)
        #endif
        // The trailing part of the summary is clear above the duration bars. A timeline grid line spans it.
        let frame = surface.frame
        let viewport = scroll.frame
        let sample = CGRect(x: viewport.minX + viewport.width * 0.8, y: summary.frame.minY - 8,
                            width: viewport.width * 0.12, height: 33)
        let scale = CGFloat(image.width) / frame.width
        let crop = try XCTUnwrap(image.cropping(to: CGRect(
            x: (sample.minX - frame.minX) * scale, y: (sample.minY - frame.minY) * scale,
            width: sample.width * scale, height: sample.height * scale
        ).integral))
        let contrast = try maximumGridLineContrast(in: crop, scale: scale)
        XCTAssertLessThan(contrast, 8, "Timeline grid line is visible inside the summary in \(name).")
    }

    private func maximumGridLineContrast(in image: CGImage, scale: CGFloat) throws -> Double {
        let bitmap = try XCTUnwrap(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = try XCTUnwrap(bitmap.data).assumingMemoryBound(to: UInt8.self)
        let rowBrightness = (0..<image.height).map { row in
            let rowStart = row * bitmap.bytesPerRow
            let brightness = (0..<image.width).reduce(0) { sum, column in sum + Int(data[rowStart + column * 4 + 1]) }
            return Double(brightness) / Double(image.width)
        }
        let offset = max(1, Int((2 * scale).rounded()))
        return (offset..<(image.height - offset)).map { row in
            let above = rowBrightness[row - offset] - rowBrightness[row]
            let below = rowBrightness[row + offset] - rowBrightness[row]
            return max(0, min(above, below), min(-above, -below))
        }.max() ?? 0
    }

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

    func testSwipingAcrossTodayDoesNotReplayThePageSlide() throws {
        let app = launch(dark: false)
        let timeline = app.scrollViews["schedule-scroll"].firstMatch
        let column = scheduleElement("schedule-calendar-column", app)
        XCTAssertTrue(app.buttons["schedule-event-review"].firstMatch.waitForExistence(timeout: 8))
        continueAfterFailure = true
        // Today's focus blocks and now line are the only terracotta on the timeline. Tomorrow has none.
        let band = (column.frame.maxY + 8)...(app.frame.height * 0.8)
        let resting = try XCTUnwrap(try terracottaExtent(XCUIScreen.main.screenshot(), in: band))
        func drag(from start: CGFloat, to end: CGFloat) {
            // Releasing a held drag leaves the page at a known offset, so only the snap to the next page remains.
            timeline.coordinate(withNormalizedOffset: CGVector(dx: start, dy: 0.6)).press(
                forDuration: 0.05, thenDragTo: timeline.coordinate(withNormalizedOffset: CGVector(dx: end, dy: 0.6)),
                withVelocity: .default, thenHoldForDuration: 0.1
            )
        }
        for round in 1...2 {
            drag(from: 0.9, to: 0.1)
            let leaving = try sampleTerracotta(in: band)
            XCTAssertFalse(leaving.contains { ($0 ?? 0) > resting / 2 },
                           "Today's page came back after moving to tomorrow, round \(round): \(leaving)")
            drag(from: 0.1, to: 0.9)
            let returning = try sampleTerracotta(in: band)
            XCTAssertFalse(returning.contains { ($0 ?? 0) <= resting / 2 },
                           "Tomorrow's page came back after moving to today, round \(round): \(returning)")
        }
        let settled = try XCTUnwrap(try terracottaExtent(XCUIScreen.main.screenshot(), in: band))
        XCTAssertEqual(settled, resting, accuracy: 2, "Today should come to rest where it started.")
    }

    /// Samples the trailing edge of terracotta on the timeline while the page settles.
    private func sampleTerracotta(in band: ClosedRange<CGFloat>) throws -> [CGFloat?] {
        var samples: [CGFloat?] = []
        let deadline = Date().addingTimeInterval(1.5)
        while Date() < deadline { samples.append(try terracottaExtent(XCUIScreen.main.screenshot(), in: band)) }
        return samples
    }

    /// The trailing edge, in points, of terracotta content within the vertical band, or nil when there is none.
    private func terracottaExtent(_ screenshot: XCUIScreenshot, in band: ClosedRange<CGFloat>) throws -> CGFloat? {
        let image = try XCTUnwrap(screenshot.image.cgImage)
        let scale = CGFloat(image.height) / screenshot.image.size.height
        let bitmap = try XCTUnwrap(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = try XCTUnwrap(bitmap.data).assumingMemoryBound(to: UInt8.self)
        var trailing: Int?
        for row in stride(from: Int(band.lowerBound * scale), to: min(image.height, Int(band.upperBound * scale)), by: 3) {
            let rowStart = row * bitmap.bytesPerRow
            for column in stride(from: image.width - 1, through: (trailing ?? -1) + 1, by: -3) {
                let pixel = rowStart + column * 4
                let red = Int(data[pixel]), green = Int(data[pixel + 1]), blue = Int(data[pixel + 2])
                if red - blue > 60 && red - green > 45 {
                    trailing = column
                    break
                }
            }
        }
        return trailing.map { CGFloat($0) / scale }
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

    func testFailedCalendarHandoffHidesOpenInCalendar() {
        let app = launch("--demo-calendar-handoff-fails", dark: false)
        let event = app.buttons["schedule-event-free"].firstMatch
        XCTAssertTrue(event.waitForExistence(timeout: 8))
        event.tap()
        XCTAssertTrue(app.staticTexts["schedule-event-detail"].firstMatch.waitForExistence(timeout: 4))
        let openCalendar = app.buttons["schedule-open-calendar"].firstMatch
        XCTAssertTrue(openCalendar.waitForExistence(timeout: 4))
        openCalendar.tap()
        XCTAssertTrue(openCalendar.waitForNonExistence(timeout: 4))
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(app.staticTexts["schedule-event-detail"].firstMatch.exists)
        capture("Calendar handoff failed", app)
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
        attach(name, screenshot)
    }

    private func attach(_ name: String, _ screenshot: XCUIScreenshot) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
