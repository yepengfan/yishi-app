import XCTest

#if DEBUG
extension YishiTaskFirstUITests {
    func testShortPriorityListEnglishLight() { checkShortPriorityList(language: "en", dark: false) }
    #if os(iOS)
    func testShortPriorityListEnglishDark() { checkShortPriorityList(language: "en", dark: true) }
    func testShortPriorityListChineseLight() { checkShortPriorityList(language: "zh-Hans", dark: false) }
    func testShortPriorityListChineseDark() { checkShortPriorityList(language: "zh-Hans", dark: true) }
    #endif

    private func checkShortPriorityList(language: String, dark: Bool) {
        let app = launchShortPriorityList(language: language, dark: dark)
        let list = app.taskPlanningList
        let card = app.descendants(matching: .any)["task-row-\(report)"].firstMatch
        let timer = app.buttons["task-timer-\(report)"]
        let collapse = app.buttons["collapse-timer"]
        show(timer, in: app)
        capture("Idle short priority list at top", app)

        tap(timer)
        tap(app.buttons["focus-control-play.fill"])
        collapseTimer(collapse, in: app)
        assertRunningTask(card, in: app, language: language)
        capture("Running short priority list after chevron collapse", app)
        let runningTop = card.frame.minY
        #if os(iOS)
        let heading = app.staticTexts[language == "en" ? "Suggested queue items" : "今日预算建议"]
        XCTAssertTrue(heading.exists)
        // Begin beside a noninteractive heading so the drag cannot activate a suggested queue.
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: app.frame.width - 3, dy: heading.frame.midY - app.frame.minY)
        )
        dragPriorityList(from: start, points: 30)
        #else
        scrollPriorityList(list, points: 30)
        #endif
        capture("Running short priority list after scrolling", app)
        let scrolledRunningTop = card.frame.minY
        card.assertHittable("The scroll gesture should leave the running task visible.")

        #if os(iOS)
        XCUIDevice.shared.press(.home)
        app.activate()
        capture("Running short priority list after foregrounding", app)
        tap(app.buttons["mini-timer-open"].firstMatch)
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].waitForExistence(timeout: 5))
        dragTimer(in: app, from: 0.48, to: 0.93, velocity: .default)
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5))
        capture("Running short priority list after reopening and collapsing", app)
        tap(app.buttons["radar-task-\(report)"])
        capture("Running short priority list with the task selected", app)
        XCTAssertGreaterThanOrEqual(card.frame.minY, list.frame.minY)
        #endif
        XCTAssertEqual(scrolledRunningTop, runningTop, accuracy: 1, "A short running list must stay at the top.")
    }

    #if os(iOS)
    func testLongPriorityListRemainsScrollable() {
        let app = launchShortPriorityList(language: "en", dark: false)
        tap(app.buttons["Later · 4"])
        let list = app.taskPlanningList
        let card = app.descendants(matching: .any)["task-row-\(report)"].firstMatch
        let timer = app.buttons["task-timer-\(report)"]
        show(timer, in: app)
        tap(timer)
        tap(app.buttons["focus-control-play.fill"])
        collapseTimer(app.buttons["collapse-timer"], in: app)
        capture("Running long priority list at top", app)
        let initialTop = card.frame.minY
        scrollPriorityList(list, points: 34)
        capture("Running long priority list at top edge", app)
        XCTAssertLessThan(card.frame.minY, initialTop - 8)
        scrollPriorityList(list, points: -180)
        tap(app.buttons["Later · 4"])
    }

    func testTodayHeaderCoversScrolledRowsEnglishLight() throws { try checkTodayHeader(language: "en", dark: false) }
    func testTodayHeaderCoversScrolledRowsEnglishDark() throws { try checkTodayHeader(language: "en", dark: true) }
    func testTodayHeaderCoversScrolledRowsChineseLight() throws { try checkTodayHeader(language: "zh-Hans", dark: false) }
    func testTodayHeaderCoversScrolledRowsChineseDark() throws { try checkTodayHeader(language: "zh-Hans", dark: true) }

    /// Rows that scroll under the "Today" header must not show through it.
    private func checkTodayHeader(language: String, dark: Bool) throws {
        let app = launch(language: language, dark: dark)
        let header = app.descendants(matching: .any)["task-priority-header"].firstMatch
        let title = app.staticTexts["task-priority-title"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 5) && title.waitForExistence(timeout: 5))
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'task-row-'"))
        let first = try XCTUnwrap(rows.allElementsBoundByIndex.min { $0.frame.minY < $1.frame.minY })
        let row = app.descendants(matching: .any)[first.identifier].firstMatch
        XCTAssertGreaterThan(row.frame.minY, header.frame.maxY, "The first row should start below the header.")
        capture("Today header at top \(language) \(dark ? "dark" : "light")", app)

        // Drag from the leading gutter so the gesture cannot hold or tap a row.
        let start = app.taskPlanningList.coordinate(withNormalizedOffset: CGVector(dx: 0.025, dy: 0.6))
        let distance = row.frame.midY - header.frame.midY
        start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                    withVelocity: .slow, thenHoldForDuration: 0.6)
        XCTAssertLessThan(row.frame.minY, header.frame.minY, "The first row should pass under the header.")
        XCTAssertGreaterThan(row.frame.maxY, header.frame.maxY, "The first row should span the header.")

        let screenshot = app.screenshot()
        capture("Today header over a scrolled row \(language) \(dark ? "dark" : "light")", app)
        let image = try XCTUnwrap(screenshot.image.cgImage)
        let scale = CGFloat(image.width) / app.frame.width
        // The band right of the title holds no header content, so anything drawn there comes from the rows.
        let band = CGRect(
            x: title.frame.maxX + 12, y: header.frame.minY + 2,
            width: row.frame.maxX - title.frame.maxX - 24, height: header.frame.height - 4
        )
        let detail = try visibleDetail(in: image, rect: band.applying(CGAffineTransform(scaleX: scale, y: scale)))
        XCTAssertLessThan(detail, 0.02, "Row content shows through the header in \(band): \(detail) of the pixels.")
    }

    /// The share of pixels in a rectangle that differ clearly from its median luminance.
    private func visibleDetail(in image: CGImage, rect: CGRect) throws -> Double {
        let crop = try XCTUnwrap(image.cropping(to: rect.integral))
        let width = crop.width
        let height = crop.height
        let bitmap = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        bitmap.draw(crop, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = try XCTUnwrap(bitmap.data).assumingMemoryBound(to: UInt8.self)
        let luminance = (0..<(width * height)).map { pixel -> Int in
            let offset = pixel * 4
            return (299 * Int(pixels[offset]) + 587 * Int(pixels[offset + 1]) + 114 * Int(pixels[offset + 2])) / 1000
        }
        let median = luminance.sorted()[luminance.count / 2]
        let differing = luminance.filter { abs($0 - median) > 10 }.count
        return Double(differing) / Double(luminance.count)
    }

    func testHeldRadarDotChangesOnlyItsTaskEnglish() { checkHeldRadarDot(language: "en", dark: false) }
    func testHeldRadarDotChangesOnlyItsTaskChinese() { checkHeldRadarDot(language: "zh-Hans", dark: true) }

    /// The radar is one list row at accessibility text sizes, so each dot must still open the menu of its own task.
    private func checkHeldRadarDot(language: String, dark: Bool) {
        let app = launchRadar(language: language, dark: dark, arguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        let (important, normal) = language == "en" ? ("Important", "Normal") : ("重要", "普通")
        let held = "radar-task-66666666-6666-6666-6666-666666666666"
        let dot = app.buttons[held].firstMatch
        XCTAssertTrue(dot.waitForExistence(timeout: 5))
        var expected = radarDotValues(in: app)
        XCTAssertGreaterThan(expected.count, 2)
        XCTAssertEqual(expected[held]?.hasPrefix("Q3"), true)

        dot.press(forDuration: 0.65)
        XCTAssertTrue(app.buttons[normal].firstMatch.waitForExistence(timeout: 5))
        capture("Held radar dot menu \(language)", app)
        XCTAssertTrue(app.buttons[normal].firstMatch.isSelected, "The menu must show the held task's importance.")
        tap(app.buttons[important].firstMatch)

        let callout = app.buttons[held.replacingOccurrences(of: "task", with: "callout")].firstMatch
        XCTAssertTrue(callout.waitForExistence(timeout: 5))
        // The callout can cover other dots. Tapping the selected dot closes it.
        tap(dot)
        XCTAssertTrue(callout.waitForNonExistence(timeout: 5))
        let changed = radarDotValues(in: app)
        XCTAssertEqual(changed[held]?.hasPrefix("Q1"), true)
        expected[held] = changed[held]
        XCTAssertEqual(changed, expected, "Only the held task may change.")
    }

    private func radarDotValues(in app: XCUIApplication) -> [String: String] {
        let dots = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'radar-task-'"))
        return Dictionary(dots.allElementsBoundByIndex.map { ($0.identifier, $0.value as? String ?? "") }) { first, _ in first }
    }
    #endif

    /// Seed deadlines count from launch, so the radar tests start at 10:00 to keep every task they hold in Today.
    /// Later in the evening the receipts task is due tomorrow, and choosing a tier for a Later dot reveals its row.
    func launchRadar(language: String, dark: Bool, arguments: [String] = []) -> XCUIApplication {
        launch(language: language, dark: dark, arguments: ["--demo-morning", "-planning.radarExpanded", "YES"] + arguments)
    }

    private func launchShortPriorityList(language: String, dark: Bool) -> XCUIApplication {
        let app = launch(language: language, dark: dark, arguments: [
            "--demo-settings", "--demo-short-priority-list", "--demo-morning", "-planning.radarExpanded", "YES",
        ])
        let laterTask = app.buttons["task-details-22222222-2222-2222-2222-222222222222"]
        if laterTask.exists {
            let label = language == "en" ? "Later · 4" : "稍后 · 4 项"
            #if os(iOS)
            tap(app.buttons[label])
            #else
            let disclosure = app.disclosureTriangles[label]
            disclosure.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 26, dy: 6)).click()
            #endif
            XCTAssertTrue(laterTask.waitForNonExistence(timeout: 5))
        }
        return app
    }

    private func scrollPriorityList(_ list: XCUIElement, points: CGFloat) {
        #if os(iOS)
        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.025, dy: 0.45))
        dragPriorityList(from: start, points: points)
        #else
        list.scroll(byDeltaX: 0, deltaY: -points)
        #endif
    }

    #if os(iOS)
    private func dragPriorityList(from start: XCUICoordinate, points: CGFloat) {
        let end = start.withOffset(CGVector(dx: 0, dy: -points))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
    }
    #endif
}
#endif
