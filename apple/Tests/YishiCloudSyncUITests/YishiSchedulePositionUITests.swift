import XCTest

/// Changing the day keeps the hours on screen. Choosing Schedule again, its shortcut and Schedule links show
/// today around now.
@MainActor
final class YishiSchedulePositionUITests: XCTestCase {
    func testDayChangesKeepTheHoursOnScreen() throws {
        continueAfterFailure = false
        let app = launchSchedule()
        let running = app.buttons["schedule-focus-running"].firstMatch
        XCTAssertTrue(running.waitForExistence(timeout: 8))
        waitUntilHittable(running)

        // Leave the landing position, so neither today's nor another day's landing can match by chance.
        scrollTowardMidnight(app)
        let row = try scheduleTopHour(in: app)
        let today = scheduleDate(in: app)
        continueAfterFailure = true

        changeDay(in: app, forward: true, shortcut: false)
        let tomorrow = waitForScheduleDate(in: app, toLeave: today)
        assertScheduleKeepsHour(row, in: app, "after moving to tomorrow")
        changeDay(in: app, forward: false, shortcut: true)
        XCTAssertEqual(waitForScheduleDate(in: app, toLeave: tomorrow), today)
        assertScheduleKeepsHour(row, in: app, "after moving back onto today")
        changeDay(in: app, forward: false, shortcut: true)
        let yesterday = waitForScheduleDate(in: app, toLeave: today)
        assertScheduleKeepsHour(row, in: app, "after moving to yesterday")
        changeDay(in: app, forward: true, shortcut: false)
        XCTAssertEqual(waitForScheduleDate(in: app, toLeave: yesterday), today)
        assertScheduleKeepsHour(row, in: app, "after moving forward onto today")

        leaveAndReturn(app)
        XCTAssertEqual(scheduleDate(in: app), today)
        assertScheduleKeepsHour(row, in: app, "after returning to Schedule")
        #if os(macOS)
        changeDay(in: app, forward: true, shortcut: true)
        XCTAssertEqual(waitForScheduleDate(in: app, toLeave: today), tomorrow)
        app.mainTestWindow.typeKey("t", modifierFlags: .command)
        XCTAssertEqual(waitForScheduleDate(in: app, toLeave: tomorrow), today)
        assertLandsAroundNow(app, leaving: row, "after Command-T")
        #endif
    }

    func testChoosingScheduleAgainReturnsToToday() throws {
        continueAfterFailure = false
        let app = launchSchedule()
        let running = app.buttons["schedule-focus-running"].firstMatch
        let todayButton = app.buttons["schedule-today"].firstMatch
        XCTAssertTrue(running.waitForExistence(timeout: 8))
        waitUntilHittable(running)
        let today = scheduleDate(in: app)
        assertScheduleChoiceReadsAsBefore(in: app)
        continueAfterFailure = true

        scrollTowardMidnight(app)
        let away = try scheduleTopHour(in: app)
        chooseScheduleAgain(in: app)
        XCTAssertEqual(scheduleDate(in: app), today)
        assertLandsAroundNow(app, leaving: away, "after choosing Schedule again on today")

        changeDay(in: app, forward: true, shortcut: false)
        let tomorrow = waitForScheduleDate(in: app, toLeave: today)
        XCTAssertFalse(todayButton.exists, "Schedule has no Today button.")
        scrollTowardMidnight(app)
        let shownTomorrow = try scheduleTopHour(in: app)
        chooseScheduleAgain(in: app)
        XCTAssertEqual(waitForScheduleDate(in: app, toLeave: tomorrow), today)
        assertLandsAroundNow(app, leaving: shownTomorrow, "after choosing Schedule again on tomorrow")

        changeDay(in: app, forward: true, shortcut: false)
        XCTAssertEqual(waitForScheduleDate(in: app, toLeave: today), tomorrow)
        scrollTowardMidnight(app)
        let kept = try scheduleTopHour(in: app)
        openScheduleFromTasks(app)
        XCTAssertEqual(scheduleDate(in: app), tomorrow, "Opening Schedule from Tasks keeps the day.")
        assertScheduleKeepsHour(kept, in: app, "after opening Schedule from Tasks")
        XCTAssertFalse(todayButton.exists, "Schedule has no Today button.")
        assertScheduleChoiceReadsAsBefore(in: app)
        #if os(macOS)
        try assertWholeSidebarRowChoosesScheduleAgain(app, today: today, tomorrow: tomorrow)
        assertSidebarArrowKeysStillSwitchPages(app, today: today, tomorrow: tomorrow)
        #else
        try assertMinimizedTabBarChoosesScheduleAgain(app, today: today, tomorrow: tomorrow)
        #endif
    }

    /// The offsets are read from every frame, so a movement that ends where it began counts too.
    func testChoosingScheduleRepeatedlyKeepsTheTimelineStill() throws {
        continueAfterFailure = false
        let app = launchSchedule(extraArguments: ["--demo-schedule-offsets"])
        waitUntilHittable(app.buttons["schedule-focus-running"].firstMatch)
        let today = scheduleDate(in: app)
        let now = try XCTUnwrap(scheduleOffsets(in: app).last, "Expected the offset of the first landing.")
        XCTAssertNotEqual(now, 0, "The fixture's now should be away from the top.")
        continueAfterFailure = true

        for pace in SchedulePace.allCases {
            let start = scheduleOffsets(in: app).count
            chooseScheduleRepeatedly(pace, in: app)
            let moves = Array(scheduleOffsets(in: app).dropFirst(start))
            XCTAssertEqual(moves, [], "Choosing Schedule \(pace) around now should move nothing.")
        }
        for pace in SchedulePace.allCases {
            scrollTowardMidnight(app)
            assertChoosingLandsOnce(pace, at: now, in: app, "from earlier today")
        }
        changeDay(in: app, forward: true, shortcut: false)
        waitForScheduleDate(in: app, toLeave: today)
        scrollTowardMidnight(app)
        assertChoosingLandsOnce(.quickly, at: now, in: app, "from tomorrow")
        XCTAssertEqual(scheduleDate(in: app), today)
    }

    private enum SchedulePace: CaseIterable {
        case slowly, quickly
    }

    private func assertChoosingLandsOnce(_ pace: SchedulePace, at now: Int, in app: XCUIApplication, _ name: String) {
        let before = scheduleOffsets(in: app)
        XCTAssertNotEqual(before.last, now, "The timeline should start away from now \(name).")
        chooseScheduleRepeatedly(pace, in: app)
        let moves = scheduleOffsets(in: app).dropFirst(before.count)
        XCTAssertEqual(Array(moves), [now], "Choosing Schedule \(pace) should go to now once \(name).")
    }

    private func chooseScheduleRepeatedly(_ pace: SchedulePace, in app: XCUIApplication) {
        #if os(iOS)
        expandTabBarIfMinimized(in: app)
        #endif
        let choice = scheduleChoice(in: app)
        for _ in 0..<4 {
            #if os(macOS)
            if pace == .slowly { choice.click() } else { choice.doubleClick() }
            #else
            if pace == .slowly { choice.tap() } else { choice.tap(withNumberOfTaps: 4, numberOfTouches: 1) }
            #endif
        }
    }

    /// Every offset the timeline has shown, in tenths of a point, once it is at rest.
    private func scheduleOffsets(in app: XCUIApplication) -> [Int] {
        let record = app.descendants(matching: .any)["schedule-offsets"].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        // Text reads as the value on Mac and as the label on iPhone.
        func read() -> String { record.label.isEmpty ? record.value as? String ?? "" : record.label }
        var value = read()
        let end = Date.now.addingTimeInterval(5)
        while Date.now < end {
            Thread.sleep(forTimeInterval: 0.5)
            let next = read()
            if next == value { break }
            value = next
        }
        return value.split(separator: " ").compactMap { Int($0) }
    }

    #if os(iOS)
    /// After a scroll down shrinks the tab bar, the tap that shows the tabs keeps the day,
    /// and choosing Schedule again then returns to today. Starts on tomorrow.
    private func assertMinimizedTabBarChoosesScheduleAgain(_ app: XCUIApplication, today: String, tomorrow: String) throws {
        let scroll = app.scrollViews["schedule-scroll"].firstMatch
        let lower = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.68))
        let upper = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.3))
        lower.press(forDuration: 0.1, thenDragTo: upper, withVelocity: .slow, thenHoldForDuration: 0)
        let minimized = NSPredicate { _, _ in self.tabBarIsMinimized(in: app) }
        let timer = app.buttons["mini-timer-open"].firstMatch
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: minimized, object: nil)], timeout: 5),
                       .completed, "Scrolling down should shrink the tab bar beside the mini timer. "
                           + "Tab \(scheduleChoice(in: app).frame), timer \(timer.exists ? "\(timer.frame)" : "missing")")
        let shown = try scheduleTopHour(in: app)
        chooseScheduleAgain(in: app)
        XCTAssertEqual(waitForScheduleDate(in: app, toLeave: tomorrow), today)
        assertLandsAroundNow(app, leaving: shown, "after choosing Schedule again from a minimized tab bar")
    }
    #endif

    #if os(macOS)
    /// A click near either end of the selected Schedule row returns to today too. Starts on tomorrow.
    private func assertWholeSidebarRowChoosesScheduleAgain(_ app: XCUIApplication, today: String, tomorrow: String) throws {
        for (edge, dx) in [("leading", 0.03), ("trailing", 0.97)] {
            if scheduleDate(in: app) == today {
                changeDay(in: app, forward: true, shortcut: false)
                XCTAssertEqual(waitForScheduleDate(in: app, toLeave: today), tomorrow)
            }
            scrollTowardMidnight(app)
            let shown = try scheduleTopHour(in: app)
            scheduleChoice(in: app).coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.5)).click()
            XCTAssertEqual(waitForScheduleDate(in: app, toLeave: tomorrow), today, "Click at the \(edge) edge")
            assertLandsAroundNow(app, leaving: shown, "after a click at the row's \(edge) edge")
            assertScheduleChoiceReadsAsBefore(in: app)
        }
    }

    /// Arrow keys in the sidebar still move between pages, and coming back keeps the day. Starts on today.
    private func assertSidebarArrowKeysStillSwitchPages(_ app: XCUIApplication, today: String, tomorrow: String) {
        changeDay(in: app, forward: true, shortcut: false)
        XCTAssertEqual(waitForScheduleDate(in: app, toLeave: today), tomorrow)
        let tasks = app.descendants(matching: .any)["task-new"].firstMatch
        openTasks(app)
        app.mainTestWindow.typeKey(.upArrow, modifierFlags: [])
        XCTAssertTrue(tasks.waitForNonExistence(timeout: 5), "Up arrow in the sidebar opens Schedule.")
        XCTAssertEqual(scheduleDate(in: app), tomorrow, "Up arrow back to Schedule keeps the day.")
        app.mainTestWindow.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(tasks.waitForExistence(timeout: 5), "Down arrow in the sidebar opens Tasks.")
        app.mainTestWindow.typeKey(.upArrow, modifierFlags: [])
        XCTAssertTrue(tasks.waitForNonExistence(timeout: 5))
        XCTAssertEqual(scheduleDate(in: app), tomorrow)
        XCTAssertTrue(scheduleChoiceIsSelected(in: app))
    }
    #endif

    private func launchSchedule(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-schedule", "--demo-tab=schedule", "--demo-no-live-activity", "--demo-light",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_AU"
        ] + extraArguments
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
    }

    /// The Schedule tab or sidebar row keeps its VoiceOver label, value and selected state.
    private func assertScheduleChoiceReadsAsBefore(in app: XCUIApplication) {
        let choice = scheduleChoice(in: app)
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        XCTAssertEqual(choice.label, "Schedule")
        XCTAssertEqual(choice.value as? String ?? "", "")
        XCTAssertTrue(scheduleChoiceIsSelected(in: app), "Schedule should read as the selected page.")
    }

    private func openTasks(_ app: XCUIApplication) {
        #if os(macOS)
        app.mainTestWindow.descendants(matching: .any)["sidebar-tasks"].firstMatch.click()
        #else
        app.tabBars.buttons["Tasks"].tap()
        #endif
        XCTAssertTrue(app.descendants(matching: .any)["task-new"].firstMatch.waitForExistence(timeout: 5))
    }

    private func openScheduleFromTasks(_ app: XCUIApplication) {
        openTasks(app)
        #if os(macOS)
        scheduleChoice(in: app).click()
        #else
        scheduleChoice(in: app).tap()
        #endif
        XCTAssertTrue(app.scrollViews["schedule-scroll"].firstMatch.waitForExistence(timeout: 5))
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
            case "schedule-calendar-summary": header = element.frame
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

    /// The Schedule tab on iPhone and iPad, or the Schedule sidebar row on Mac.
    func scheduleChoice(in app: XCUIApplication) -> XCUIElement {
        #if os(macOS)
        app.mainTestWindow.descendants(matching: .any)["sidebar-schedule"].firstMatch
        #else
        let names = ["Schedule", "日程"]
        let tab = app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", names)).firstMatch
        // iPad shows its tabs at the top without a tab bar element.
        return tab.exists ? tab : app.buttons.matching(
            NSPredicate(format: "label IN %@ AND identifier != %@", names, "schedule-date")
        ).firstMatch
        #endif
    }

    /// The Mac sidebar reports selection on the outline row that holds the Schedule label.
    func scheduleChoiceIsSelected(in app: XCUIApplication) -> Bool {
        #if os(macOS)
        app.mainTestWindow.outlineRows.containing(.any, identifier: "sidebar-schedule").firstMatch.isSelected
        #else
        scheduleChoice(in: app).isSelected
        #endif
    }

    /// Chooses Schedule while it is showing, which returns to today around now.
    func chooseScheduleAgain(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let choice = scheduleChoice(in: app)
        XCTAssertTrue(choice.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(scheduleChoiceIsSelected(in: app), "Schedule should already be showing.", file: file, line: line)
        #if os(macOS)
        choice.click()
        #else
        expandTabBarIfMinimized(in: app, file: file, line: line)
        choice.tap()
        #endif
    }

    #if os(iOS)
    /// Whether the tab bar has shrunk to the Schedule tab beside the mini timer after a scroll down.
    func tabBarIsMinimized(in app: XCUIApplication) -> Bool {
        let timer = app.buttons["mini-timer-open"].firstMatch
        return timer.exists && abs(scheduleChoice(in: app).frame.midY - timer.frame.midY) < 20
    }

    /// The system spends the first tap on a minimized tab bar on showing its tabs, and keeps the page as it is.
    func expandTabBarIfMinimized(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        guard tabBarIsMinimized(in: app) else { return }
        let day = scheduleDate(in: app)
        scheduleChoice(in: app).tap()
        let expanded = NSPredicate { _, _ in !self.tabBarIsMinimized(in: app) }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: expanded, object: nil)], timeout: 5),
                       .completed, "The tab bar should show its tabs.", file: file, line: line)
        XCTAssertEqual(scheduleDate(in: app), day, "Showing the tabs keeps the day.", file: file, line: line)
    }
    #endif

    /// The day under the Schedule title.
    func scheduleDate(in app: XCUIApplication) -> String {
        let title = app.buttons.matching(identifier: "schedule-date").firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        return title.value as? String ?? title.label
    }

    /// Waits until the title shows a day other than `day`, and returns it.
    @discardableResult
    func waitForScheduleDate(
        in app: XCUIApplication, toLeave day: String, file: StaticString = #filePath, line: UInt = #line
    ) -> String {
        let title = app.buttons.matching(identifier: "schedule-date").firstMatch
        let changed = NSPredicate { _, _ in title.exists && (title.value as? String ?? title.label) != day }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: changed, object: nil)], timeout: 5),
                       .completed, "The Schedule day should change from \(day).", file: file, line: line)
        return title.value as? String ?? title.label
    }

    /// After a landing, the first hour label below the pinned header is whole.
    func assertHourLabelsClearHeader(in app: XCUIApplication, near block: XCUIElement) {
        let ready = NSPredicate { _, _ in block.exists && block.isHittable }
        let expectation = XCTNSPredicateExpectation(predicate: ready, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)

        let viewport = app.scrollViews["schedule-scroll"].firstMatch.frame
        let columnHeader = app.descendants(matching: .any).matching(identifier: "schedule-calendar-summary").firstMatch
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
