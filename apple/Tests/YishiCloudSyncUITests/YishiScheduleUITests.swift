import XCTest

@MainActor
final class YishiScheduleUITests: XCTestCase {
    func testEnglishLight() { exerciseSchedule(language: "en", dark: false) }
    func testEnglishDark() { exerciseSchedule(language: "en", dark: true) }
    func testChineseLight() { exerciseSchedule(language: "zh-Hans", dark: false) }
    func testChineseDark() { exerciseSchedule(language: "zh-Hans", dark: true) }

    private func exerciseSchedule(language: String, dark: Bool) {
        continueAfterFailure = false
        let app = launchScheduleFixture(language: language, dark: dark)
        XCTAssertTrue(element("task-new", in: app).waitForExistence(timeout: 8))
        #if os(iOS)
        let tasksBar = app.navigationBars.firstMatch.frame
        capture("00 Tasks navigation bar", app)
        #else
        assertNoMacToolbarTimer(in: app)
        #endif
        openSchedule(in: app, language: language)
        capture("00 Schedule initial toolbar", app)

        let breakdown = element("schedule-breakdown-open", in: app)
        assertScheduleTitle(in: app, language: language)
        assertDate(in: app, language: language, day: .now)
        XCTAssertFalse(element("schedule-today", in: app).exists)
        #if os(macOS)
        assertMacToolbar(in: app, inspectorOpen: true)
        activate(breakdown)
        assertMacToolbar(in: app, inspectorOpen: false)
        capture("01 Schedule inspector closed", app)
        #else
        let scheduleBar = app.navigationBars.firstMatch.frame
        let title = element("schedule-date", in: app)
        XCTAssertEqual(scheduleBar.height, tasksBar.height, accuracy: 1)
        XCTAssertEqual(title.frame.midX, scheduleBar.midX, accuracy: 2)
        XCTAssertGreaterThanOrEqual(title.frame.height, 44)
        XCTAssertFalse(element("schedule-previous", in: app).exists)
        XCTAssertFalse(element("schedule-next", in: app).exists)
        #endif

        let running = app.buttons["schedule-focus-running"].firstMatch
        XCTAssertTrue(running.waitForExistence(timeout: 5))
        assertHourLabelsClearHeader(in: app, near: running)
        if language == "en", !dark {
            let attachment = XCTAttachment(string: app.debugDescription)
            attachment.name = "Schedule accessibility hierarchy"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        capture("01 Today running", app)
        activate(running)
        XCTAssertTrue(element("schedule-focus-detail", in: app).waitForExistence(timeout: 4))
        capture("02 Session detail", app)
        activate(app.buttons["schedule-open-task"].firstMatch)
        XCTAssertTrue(element("task-new", in: app).waitForExistence(timeout: 5))
        let revealed = app.buttons["task-details-11111111-1111-1111-1111-111111111111"].firstMatch
        waitForSelection(of: revealed)

        openSchedule(in: app, language: language)
        exerciseBreakdown(in: app, button: breakdown)
        exerciseCalendar(in: app, language: language)
        exerciseDatePicker(in: app, language: language)
        captureScrolledToday(in: app, language: language)
        exerciseDays(in: app, language: language)
        #if os(macOS)
        exerciseMacCommands(in: app, language: language)
        #endif
    }

    private func exerciseDays(in app: XCUIApplication, language: String) {
        let today = element("schedule-today", in: app)
        moveDay(in: app, forward: false)
        assertDate(in: app, language: language, day: date(offset: -1))
        XCTAssertTrue(today.exists)
        assertHourLabelsClearHeader(in: app, near: app.buttons["schedule-focus-overrun"].firstMatch)
        capture("04 Past day", app)
        activate(today)
        XCTAssertTrue(today.waitForNonExistence(timeout: 4))
        assertDate(in: app, language: language, day: .now)
        let running = app.buttons["schedule-focus-running"].firstMatch
        assertHourLabelsClearHeader(in: app, near: running)
        moveDay(in: app, forward: true)
        assertDate(in: app, language: language, day: date(offset: 1))
        assertHourLabelsClearHeader(in: app, near: app.buttons["schedule-event-tomorrow"].firstMatch)
        XCTAssertFalse(running.isHittable)
        capture("05 Future day", app)

        exerciseEmptyCalendarDay(in: app, language: language)
        activate(today)
        assertHourLabelsClearHeader(in: app, near: running)
        captureTodayAtTop(in: app)
    }

    #if os(iOS)
    func testPagingAcrossMonthKeepsVerticalGesturesAndTitleInSync() throws {
        continueAfterFailure = false
        let app = launchScheduleFixture(language: "en", dark: false)
        openSchedule(in: app, language: "en")
        let timeline = app.scrollViews["schedule-scroll"].firstMatch
        let column = element("schedule-calendar-column", in: app)
        let hour = element("schedule-hour-13", in: app)
        let initialHeadingY = column.frame.midY
        let initialHourY = hour.frame.midY
        let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.61, dy: 0.73))
        start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: -70, dy: -170)))
        assertDate(in: app, language: "en", day: .now)
        XCTAssertLessThan(hour.frame.midY, initialHourY - 60)
        let afterDiagonal = hour.frame.midY
        timeline.swipeUp(velocity: .fast)
        assertDate(in: app, language: "en", day: .now)
        XCTAssertLessThan(hour.frame.midY, afterDiagonal)
        XCTAssertEqual(column.frame.midY, initialHeadingY, accuracy: 1)

        let calendar = Calendar.current
        let month = try XCTUnwrap(calendar.dateInterval(of: .month, for: .now))
        let finalDay = date(offset: -1, from: month.end)
        if calendar.isDateInToday(finalDay) {
            pickDate(in: app, language: "en", day: date(offset: -1, from: finalDay))
            moveDay(in: app, forward: true)
        } else {
            pickDate(in: app, language: "en", day: finalDay)
        }
        assertDate(in: app, language: "en", day: finalDay)
        moveDay(in: app, forward: true)
        assertDate(in: app, language: "en", day: month.end)
        moveDay(in: app, forward: true)
        assertDate(in: app, language: "en", day: date(offset: 1, from: month.end))
        moveDay(in: app, forward: false)
        assertDate(in: app, language: "en", day: month.end)
    }

    func testTimelineMinimizesTabBarWithTimerAccessory() {
        continueAfterFailure = false
        let app = launchScheduleFixture(language: "en", dark: false)
        openSchedule(in: app, language: "en")
        let timer = app.buttons["mini-timer-open"].firstMatch
        let tab = app.tabBars.buttons["Schedule"].firstMatch
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(tab.frame.midY - timer.frame.midY, 28)

        let scroll = app.scrollViews["schedule-scroll"].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 4))
        let lower = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68))
        let upper = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        lower.press(forDuration: 0.1, thenDragTo: upper, withVelocity: .slow, thenHoldForDuration: 0)
        let collapsed = NSPredicate { _, _ in
            tab.isHittable && timer.isHittable && abs(tab.frame.midY - timer.frame.midY) < 20
        }
        let expectation = XCTNSPredicateExpectation(predicate: collapsed, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
        capture("06 Timer accessory with minimized tab bar", app)
    }

    func testFailedCalendarHandoffHidesOpenInCalendar() {
        continueAfterFailure = false
        let app = launchScheduleFixture(language: "en", dark: false, arguments: ["--demo-calendar-handoff-fails"])
        openSchedule(in: app, language: "en")
        activate(app.buttons["schedule-event-free"].firstMatch)
        XCTAssertTrue(element("schedule-event-detail", in: app).waitForExistence(timeout: 4))
        let openCalendar = app.buttons["schedule-open-calendar"].firstMatch
        activate(openCalendar)
        XCTAssertTrue(openCalendar.waitForNonExistence(timeout: 4))
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(element("schedule-event-detail", in: app).exists)
        capture("14 Calendar handoff failed", app)
    }
    #endif

    private func launchScheduleFixture(language: String, dark: Bool, arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-schedule", "--demo-no-live-activity", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN"
        ] + arguments
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
    }

    private func assertScheduleTitle(in app: XCUIApplication, language: String) {
        let title = language == "en" ? "Schedule" : "日程"
        XCTAssertEqual(element("schedule-date", in: app).label, title)
    }

    private func date(offset: Int, from day: Date = .now) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: day) ?? day
    }

    private func assertDate(in app: XCUIApplication, language: String, day: Date) {
        let calendar = Calendar.current
        let locale = Locale(identifier: language == "en" ? "en_AU" : "zh_CN")
        let label = day.formatted(
            Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                .weekday(.abbreviated).month(.abbreviated).day()
        )
        let subtitle = app.buttons.matching(identifier: "schedule-date").firstMatch
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            subtitle.exists && (subtitle.label == label || subtitle.value as? String == label)
        }, object: nil)
        XCTAssertEqual(
            XCTWaiter.wait(for: [changed], timeout: 4), .completed,
            "Expected selected date \(label), observed \(subtitle.debugDescription)."
        )
    }

    private func moveDay(in app: XCUIApplication, forward: Bool) {
        #if os(macOS)
        activate(element(forward ? "schedule-next" : "schedule-previous", in: app))
        #else
        let timeline = app.scrollViews["schedule-scroll"].firstMatch
        let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: forward ? 0.83 : 0.17, dy: 0.63))
        let end = timeline.coordinate(withNormalizedOffset: CGVector(dx: forward ? 0.17 : 0.83, dy: 0.63))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        #endif
    }

    private func exerciseDatePicker(in app: XCUIApplication, language: String) {
        let calendar = Calendar.current
        let now = Date.now
        let target = date(offset: calendar.component(.day, from: now) > 7 ? -7 : 7, from: now)
        pickDate(in: app, language: language, day: target, screenshot: true)
        XCTAssertTrue(element("schedule-today", in: app).exists)
        activate(element("schedule-today", in: app))
        assertDate(in: app, language: language, day: now)
    }

    private func pickDate(in app: XCUIApplication, language: String, day: Date, screenshot: Bool = false) {
        activate(element("schedule-date", in: app))
        let picker = element("schedule-date-picker", in: app)
        XCTAssertTrue(picker.waitForExistence(timeout: 4))
        if screenshot { capture("10 Date picker", app) }
        let locale = Locale(identifier: language == "en" ? "en_AU" : "zh_CN")
        #if os(macOS)
        // The graphical Mac DatePicker exposes month controls as children and handles its day grid itself.
        var calendar = Calendar.current
        calendar.locale = locale
        let monthStart = calendar.dateInterval(of: .month, for: day)?.start ?? day
        let leadingDays = (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7
        let index = leadingDays + calendar.component(.day, from: day) - 1
        let column = Double(index % 7)
        let week = Double(index / 7)
        picker.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + (column - 3) * 0.13, dy: 0.32 + week * 0.12)).click()
        #else
        let fullDate = day.formatted(.dateTime.locale(locale).year().month(.wide).day().weekday(.wide))
        let number = String(Calendar.current.component(.day, from: day))
        let cells = picker.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS[c] %@ OR label == %@", fullDate, number
        ))
        activate(cells.firstMatch)
        #endif
        XCTAssertTrue(picker.waitForNonExistence(timeout: 4))
        assertDate(in: app, language: language, day: day)
    }

    private func captureScrolledToday(in app: XCUIApplication, language: String) {
        let scroll = app.scrollViews["schedule-scroll"].firstMatch
        let heading = element("schedule-calendar-column", in: app)
        let running = app.buttons["schedule-focus-running"].firstMatch
        let date = element("schedule-date", in: app)
        XCTAssertTrue(heading.exists)
        XCTAssertTrue(running.isHittable)
        let headingY = heading.frame.minY
        let scrollDistance = running.frame.midY - date.frame.midY
        #if os(macOS)
        scroll.scroll(byDeltaX: 0, deltaY: -scrollDistance)
        #else
        let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.82))
        let end = start.withOffset(CGVector(dx: 0, dy: -scrollDistance))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
        #endif
        XCTAssertEqual(heading.frame.minY, headingY, accuracy: 1)
        XCTAssertTrue(!running.isHittable || running.frame.midY < heading.frame.maxY)
        assertDate(in: app, language: language, day: .now)
        capture("06 Today scrolled", app)
    }

    private func captureTodayAtTop(in app: XCUIApplication) {
        let scroll = app.scrollViews["schedule-scroll"].firstMatch
        let firstHours = app.descendants(matching: .any).matching(identifier: "schedule-hour-0")
        let heading = element("schedule-calendar-column", in: app)
        let atTop = {
            let viewport = scroll.frame
            let top = heading.frame.maxY
            return firstHours.allElementsBoundByIndex.map(\.frame).contains { frame in
                viewport.minX <= frame.midX && frame.midX <= viewport.maxX && (0...25).contains(frame.minY - top)
            }
        }
        #if os(macOS)
        scroll.scroll(byDeltaX: 0, deltaY: 1200)
        #else
        for _ in 0..<3 where !atTop() {
            scroll.swipeDown(velocity: .fast)
        }
        #endif
        capture("07 Today at top", app)
        XCTAssertTrue(atTop(), "Expected midnight immediately below the pinned Schedule header.")
    }

    private func exerciseEmptyCalendarDay(in app: XCUIApplication, language: String) {
        moveDay(in: app, forward: true)
        assertDate(in: app, language: language, day: date(offset: 2))
        let summary = element("schedule-calendar-summary", in: app)
        let expected = language == "en" ? #"(?<![0-9])0\s*min\.?$"# : #"(?<![0-9])0\s*分钟$"#
        let noCalendarTime = NSPredicate { _, _ in
            summary.exists && [summary.label, summary.value as? String ?? ""]
                .contains { $0.range(of: expected, options: .regularExpression) != nil }
        }
        let expectation = XCTNSPredicateExpectation(predicate: noCalendarTime, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 4), .completed, summary.debugDescription)
        capture("08 No calendar events", app)
        #if os(macOS)
        assertMacToolbar(in: app, inspectorOpen: false)
        let toggle = element("schedule-breakdown-open", in: app)
        activate(toggle)
        assertMacToolbar(in: app, inspectorOpen: true)
        capture("09 No calendar events with inspector open", app)
        activate(toggle)
        #endif
    }

    private func exerciseBreakdown(in app: XCUIApplication, button: XCUIElement) {
        #if os(iOS)
        XCTAssertFalse(app.buttons["schedule-timed"].exists)
        activate(button)
        #endif
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "schedule-task-")).firstMatch
        #if os(macOS)
        if !row.exists { activate(button) }
        assertMacToolbar(in: app, inspectorOpen: true)
        #endif
        activate(row)
        capture("03 Breakdown", app)
        #if os(iOS)
        activate(app.buttons["schedule-breakdown-done"].firstMatch)
        #endif
        let running = app.buttons["schedule-focus-running"].firstMatch
        waitForSelection(of: running)
        #if os(iOS)
        activate(button)
        #endif
        activate(row)
        #if os(iOS)
        activate(app.buttons["schedule-breakdown-done"].firstMatch)
        #else
        activate(button)
        XCTAssertTrue(row.waitForNonExistence(timeout: 4))
        #endif
        XCTAssertFalse(running.isSelected)
    }

    private func exerciseCalendar(in app: XCUIApplication, language: String) {
        activate(app.buttons["schedule-event-free"].firstMatch)
        XCTAssertTrue(element("schedule-event-detail", in: app).waitForExistence(timeout: 4))
        XCTAssertTrue(element("schedule-event-free-marker", in: app).exists)
        XCTAssertTrue(element("schedule-event-datetime", in: app).exists)
        XCTAssertTrue(element("schedule-event-calendar", in: app).exists)
        let recurrence = element("schedule-event-repeat", in: app)
        XCTAssertTrue(recurrence.waitForExistence(timeout: 4))
        let expectedRepeat = language == "en" ? "Daily" : "每天"
        XCTAssertTrue(recurrence.label.contains(expectedRepeat) || recurrence.value as? String == expectedRepeat)
        let location = element("schedule-event-location", in: app)
        let expectedLocation = language == "en" ? "Demo Library" : "示例图书馆"
        XCTAssertTrue(location.label.contains(expectedLocation) || location.value as? String == expectedLocation)
        XCTAssertTrue(element("schedule-event-notes", in: app).exists)
        XCTAssertTrue(element("schedule-open-calendar", in: app).exists)
        let destructiveActions = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Delete Event", "Edit", "Alert", "删除日程", "编辑", "提醒"]
        ))
        XCTAssertFalse(destructiveActions.firstMatch.exists)
        capture("12 Read-only calendar event", app)
        let close = app.buttons["schedule-detail-done"].firstMatch
        #if os(iOS)
        expandCalendarDetail(in: app, close: close)
        #endif
        activate(close)
        XCTAssertTrue(element("schedule-event-detail", in: app).waitForNonExistence(timeout: 4))
    }

    private func openSchedule(in app: XCUIApplication, language: String) {
        #if os(macOS)
        let schedule = element("sidebar-schedule", in: app)
        let tasks = element("sidebar-tasks", in: app)
        XCTAssertLessThan(schedule.frame.minY, tasks.frame.minY)
        activate(schedule)
        #else
        let title = language == "en" ? "Schedule" : "日程"
        let tab = app.tabBars.buttons[title]
        XCTAssertTrue(tab.waitForExistence(timeout: 4))
        XCTAssertEqual(app.tabBars.buttons.element(boundBy: 0).label, title)
        activate(tab)
        #endif
    }

    private func waitForSelection(of element: XCUIElement) {
        let selected = NSPredicate { _, _ in element.exists && element.isSelected }
        let expectation = XCTNSPredicateExpectation(predicate: selected, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 4), .completed)
    }

    private func assertHourLabelsClearHeader(in app: XCUIApplication, near block: XCUIElement) {
        let ready = NSPredicate { _, _ in block.exists && block.isHittable }
        let expectation = XCTNSPredicateExpectation(predicate: ready, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)

        let viewport = app.scrollViews["schedule-scroll"].firstMatch.frame
        let columnHeader = element("schedule-calendar-column", in: app)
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

#if os(iOS)
extension YishiScheduleUITests {
    private func expandCalendarDetail(in app: XCUIApplication, close: XCUIElement) {
        let mediumTop = close.frame.minY
        let grabber = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: mediumTop - app.frame.minY - 6))
        let destination = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.16))
        grabber.press(forDuration: 0.08, thenDragTo: destination, withVelocity: .fast, thenHoldForDuration: 0)
        let expanded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            close.frame.minY < mediumTop - 80
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expanded], timeout: 4), .completed)
        capture("13 Read-only calendar event expanded", app)
    }
}
#elseif os(macOS)
extension YishiScheduleUITests {
    private func assertMacToolbar(in app: XCUIApplication, inspectorOpen: Bool) {
        let window = app.mainTestWindow
        assertNoMacToolbarTimer(in: app)
        let previous = element("schedule-previous", in: app)
        let next = element("schedule-next", in: app)
        let date = element("schedule-date", in: app)
        let breakdown = element("schedule-breakdown", in: app)
        if inspectorOpen {
            XCTAssertTrue(breakdown.waitForExistence(timeout: 4))
        } else {
            XCTAssertTrue(breakdown.waitForNonExistence(timeout: 4))
        }
        let toggles = app.buttons.matching(identifier: "schedule-breakdown-open")
        let toggle = toggles.firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 4))
        XCTAssertEqual(toggles.count, 1)
        XCTAssertLessThan(app.sidebarToolbarButton.frame.midX, previous.frame.midX)
        XCTAssertLessThan(previous.frame.midX, next.frame.midX)
        XCTAssertLessThan(next.frame.midX, date.frame.midX)
        XCTAssertLessThan(window.frame.maxX - toggle.frame.maxX, 48)
        let today = element("schedule-today", in: app)
        XCTAssertEqual(window.toolbars.buttons.count, today.exists ? 6 : 5)
        if today.exists {
            XCTAssertLessThan(previous.frame.midX, today.frame.midX)
            XCTAssertLessThan(today.frame.midX, next.frame.midX)
        }
        let calendarSummary = element("schedule-calendar-summary", in: app)
        XCTAssertGreaterThanOrEqual(calendarSummary.frame.minY, date.frame.maxY)
        let timedSummary = element("schedule-timed-summary", in: app)
        if !today.exists || timedSummary.exists {
            XCTAssertGreaterThanOrEqual(timedSummary.frame.minY, date.frame.maxY)
        }
        if inspectorOpen {
            XCTAssertGreaterThan(toggle.frame.midX, breakdown.frame.minX)
        }
    }

    private func assertNoMacToolbarTimer(in app: XCUIApplication) {
        let timer = NSPredicate(format: "identifier BEGINSWITH %@", "mini-timer-")
        XCTAssertEqual(app.mainTestWindow.toolbars.buttons.matching(timer).count, 0)
    }

    private func exerciseMacCommands(in app: XCUIApplication, language: String) {
        let window = app.mainTestWindow
        window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: 0, dy: -window.frame.minY))
            .hover()
        let menuBarItems = app.menuBars.menuBarItems
        let menuBarItem = menuBarItems["View"].exists ? menuBarItems["View"] : menuBarItems["显示"]
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in menuBarItem.isHittable }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed, menuBarItem.debugDescription)
        activate(menuBarItem)
        let menu = menuBarItem.menus.firstMatch
        let items = language == "en" ? ["Previous Day", "Next Day", "Today", "Go to Date"] : ["前一天", "后一天", "今天", "前往日期"]
        for item in items {
            XCTAssertTrue(menu.menuItems[item].exists, "Expected \(item) in the View menu. \(menu.debugDescription)")
        }
        let inspector = ["Show Inspector", "显示检查器", "Show检查器"]
            .map { menu.menuItems[$0] }.first(where: \.exists) ?? menu.menuItems["Show Inspector"]
        let attachment = XCTAttachment(screenshot: menu.screenshot())
        attachment.name = "11 Schedule View menu"
        attachment.lifetime = .keepAlways
        add(attachment)
        activate(inspector)
        XCTAssertTrue(element("schedule-breakdown", in: app).waitForExistence(timeout: 4))
        activate(element("schedule-breakdown-open", in: app))

        window.typeKey(XCUIKeyboardKey.leftArrow.rawValue, modifierFlags: .command)
        assertDate(in: app, language: language, day: date(offset: -1))
        window.typeKey(XCUIKeyboardKey.rightArrow.rawValue, modifierFlags: .command)
        assertDate(in: app, language: language, day: .now)
        window.typeKey(XCUIKeyboardKey.rightArrow.rawValue, modifierFlags: .command)
        assertDate(in: app, language: language, day: date(offset: 1))
        window.typeKey("t", modifierFlags: .command)
        assertDate(in: app, language: language, day: .now)
        window.typeKey("t", modifierFlags: [.shift, .command])
        XCTAssertTrue(element("schedule-date-picker", in: app).waitForExistence(timeout: 4))
        window.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
    }
}
#endif
