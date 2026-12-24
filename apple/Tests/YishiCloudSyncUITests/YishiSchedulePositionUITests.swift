import XCTest

/// Changing the day keeps the hours on screen. Only Today, its shortcut and Schedule links show the hours around now.
@MainActor
final class YishiSchedulePositionUITests: XCTestCase {
    func testDayChangesKeepTheHoursOnScreen() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-schedule", "--demo-tab=schedule", "--demo-no-live-activity", "--demo-light",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_AU"
        ]
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        let running = app.buttons["schedule-focus-running"].firstMatch
        let today = app.buttons["schedule-today"].firstMatch
        XCTAssertTrue(running.waitForExistence(timeout: 8))
        waitUntilHittable(running)

        // Leave the landing position, so neither today's nor another day's landing can match by chance.
        scrollTowardMidnight(app)
        let row = try scheduleTopHour(in: app)
        continueAfterFailure = true

        changeDay(in: app, forward: true, shortcut: false)
        XCTAssertTrue(today.waitForExistence(timeout: 4))
        assertScheduleKeepsHour(row, in: app, "after moving to tomorrow")
        changeDay(in: app, forward: false, shortcut: true)
        XCTAssertTrue(today.waitForNonExistence(timeout: 4))
        assertScheduleKeepsHour(row, in: app, "after moving back onto today")
        changeDay(in: app, forward: false, shortcut: true)
        XCTAssertTrue(today.waitForExistence(timeout: 4))
        assertScheduleKeepsHour(row, in: app, "after moving to yesterday")
        changeDay(in: app, forward: true, shortcut: false)
        XCTAssertTrue(today.waitForNonExistence(timeout: 4))
        assertScheduleKeepsHour(row, in: app, "after moving forward onto today")

        leaveAndReturn(app)
        assertScheduleKeepsHour(row, in: app, "after returning to Schedule")

        changeDay(in: app, forward: true, shortcut: false)
        XCTAssertTrue(today.waitForExistence(timeout: 4))
        today.trigger()
        XCTAssertTrue(today.waitForNonExistence(timeout: 4))
        assertLandsAroundNow(app, leaving: row, "after Today")
        #if os(macOS)
        scrollTowardMidnight(app)
        let shortcutRow = try scheduleTopHour(in: app)
        changeDay(in: app, forward: true, shortcut: true)
        XCTAssertTrue(today.waitForExistence(timeout: 4))
        app.mainTestWindow.typeKey("t", modifierFlags: .command)
        XCTAssertTrue(today.waitForNonExistence(timeout: 4))
        assertLandsAroundNow(app, leaving: shortcutRow, "after Command-T")
        #endif
    }

    private func scrollTowardMidnight(_ app: XCUIApplication) {
        let scroll = app.scrollViews["schedule-scroll"].firstMatch
        #if os(macOS)
        scroll.scroll(byDeltaX: 0, deltaY: 250)
        #else
        let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.35))
        start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 250)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
        #endif
    }

    private func changeDay(in app: XCUIApplication, forward: Bool, shortcut: Bool) {
        #if os(macOS)
        if shortcut {
            let key = forward ? XCUIKeyboardKey.rightArrow : XCUIKeyboardKey.leftArrow
            app.mainTestWindow.typeKey(key.rawValue, modifierFlags: .command)
        } else {
            app.buttons[forward ? "schedule-next" : "schedule-previous"].firstMatch.click()
        }
        #else
        let timeline = app.scrollViews["schedule-scroll"].firstMatch
        let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: forward ? 0.83 : 0.17, dy: 0.63))
        let end = timeline.coordinate(withNormalizedOffset: CGVector(dx: forward ? 0.17 : 0.83, dy: 0.63))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        #endif
    }

    private func leaveAndReturn(_ app: XCUIApplication) {
        #if os(macOS)
        let schedule = app.descendants(matching: .any)["sidebar-schedule"].firstMatch
        app.descendants(matching: .any)["sidebar-tasks"].firstMatch.click()
        XCTAssertTrue(app.descendants(matching: .any)["task-new"].firstMatch.waitForExistence(timeout: 5))
        schedule.click()
        #else
        app.tabBars.buttons["Tasks"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["task-new"].firstMatch.waitForExistence(timeout: 5))
        app.tabBars.buttons["Schedule"].tap()
        let breakdown = app.buttons["schedule-breakdown-open"].firstMatch
        XCTAssertTrue(breakdown.waitForExistence(timeout: 5))
        breakdown.tap()
        let done = app.buttons["schedule-breakdown-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        #endif
        XCTAssertTrue(app.scrollViews["schedule-scroll"].firstMatch.waitForExistence(timeout: 5))
    }

    private func assertLandsAroundNow(_ app: XCUIApplication, leaving row: ScheduleHourRow, _ name: String) {
        let running = app.buttons["schedule-focus-running"].firstMatch
        let now = app.descendants(matching: .any)["schedule-now-line"].firstMatch
        let scroll = app.scrollViews["schedule-scroll"].firstMatch
        let landed = NSPredicate { _, _ in
            running.exists && running.isHittable && now.exists && scroll.frame.contains(now.frame.midPoint)
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: landed, object: nil)], timeout: 5),
                       .completed, "The timeline should show the hours around now \(name).")
        assertHourLabelsClearHeader(in: app, near: running)
        XCTAssertNotEqual(try? scheduleTopHour(in: app).identifier, row.identifier, name)
    }

    private func waitUntilHittable(_ element: XCUIElement) {
        let ready = NSPredicate { _, _ in element.exists && element.isHittable }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: nil)], timeout: 5),
                       .completed, element.debugDescription)
    }
}

struct ScheduleHourRow {
    let identifier: String
    let minY: CGFloat
}

@MainActor
extension XCTestCase {
    /// The first hour label that is wholly below the pinned Schedule header, once scrolling has come to rest.
    func scheduleTopHour(in app: XCUIApplication) throws -> ScheduleHourRow {
        var row = try currentScheduleTopHour(in: app)
        let end = Date.now.addingTimeInterval(3)
        while Date.now < end {
            Thread.sleep(forTimeInterval: 0.3)
            let next = try currentScheduleTopHour(in: app)
            if next.identifier == row.identifier, abs(next.minY - row.minY) < 0.5 { break }
            row = next
        }
        return row
    }

    private func currentScheduleTopHour(in app: XCUIApplication) throws -> ScheduleHourRow {
        var header: CGRect?
        var viewport: CGRect?
        var hours: [(String, CGRect)] = []
        func visit(_ element: any XCUIElementSnapshot) {
            switch element.identifier {
            case "schedule-calendar-column": header = element.frame
            case "schedule-scroll": viewport = viewport ?? element.frame
            case let id where id.hasPrefix("schedule-hour-"): hours.append((id, element.frame))
            default: break
            }
            element.children.forEach(visit)
        }
        visit(try app.snapshot())
        let scroll = try XCTUnwrap(viewport, "Expected the Schedule timeline.")
        let top = max(scroll.minY, try XCTUnwrap(header, "Expected the Calendar column heading.").maxY)
        let first = hours
            .filter { $0.1.minY >= top - 0.5 && $0.1.maxY <= scroll.maxY }
            .filter { scroll.minX <= $0.1.midX && $0.1.midX <= scroll.maxX }
            .min { $0.1.minY < $1.1.minY }
        let (identifier, frame) = try XCTUnwrap(first, "Expected a whole hour label below the header.")
        return ScheduleHourRow(identifier: identifier, minY: frame.minY)
    }

    /// After a landing, the first hour label below the pinned header is whole.
    func assertHourLabelsClearHeader(in app: XCUIApplication, near block: XCUIElement) {
        let ready = NSPredicate { _, _ in block.exists && block.isHittable }
        let expectation = XCTNSPredicateExpectation(predicate: ready, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)

        let viewport = app.scrollViews["schedule-scroll"].firstMatch.frame
        let columnHeader = app.descendants(matching: .any).matching(identifier: "schedule-calendar-column").firstMatch
        XCTAssertTrue(columnHeader.exists, "Expected the Calendar column heading.")
        let contentTop = max(viewport.minY, columnHeader.frame.maxY)
        let labels = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "schedule-hour-"))
        let firstVisible = labels.allElementsBoundByIndex
            .map(\.frame)
            .filter { $0.maxY > contentTop + 1 && $0.minY < viewport.maxY }
            .min { $0.minY < $1.minY }
        guard let firstVisible else {
            return XCTFail("Expected at least one visible hour label.")
        }
        XCTAssertGreaterThanOrEqual(firstVisible.minY, contentTop + 2, "An hour label is clipped at the top.")
    }

    /// The same hour label stays at the same height while the new day settles.
    func assertScheduleKeepsHour(
        _ row: ScheduleHourRow, in app: XCUIApplication, _ name: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        // The pager keeps the neighboring days beside the shown one, so read the label inside the viewport.
        let viewport = app.scrollViews["schedule-scroll"].firstMatch.frame
        let labels = app.descendants(matching: .any).matching(identifier: row.identifier)
        var samples: [CGFloat?] = []
        let end = Date.now.addingTimeInterval(1.5)
        while Date.now < end {
            let shown = labels.allElementsBoundByIndex.map(\.frame).first { viewport.minX <= $0.midX && $0.midX <= viewport.maxX }
            samples.append(shown?.minY)
            Thread.sleep(forTimeInterval: 0.15)
        }
        let moved = samples.contains { ($0.map { abs($0 - row.minY) } ?? .infinity) > 1 }
        XCTAssertFalse(moved, "\(row.identifier) moved from y \(row.minY) \(name): \(samples)", file: file, line: line)
    }
}

private extension CGRect {
    var midPoint: CGPoint { CGPoint(x: midX, y: midY) }
}

private extension XCUIElement {
    func trigger() {
        #if os(macOS)
        click()
        #else
        tap()
        #endif
    }
}
