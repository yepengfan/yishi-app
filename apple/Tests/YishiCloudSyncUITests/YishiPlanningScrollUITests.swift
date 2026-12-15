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
        let list = app.scrollViews["task-planning-scroll"].firstMatch
        let card = app.descendants(matching: .any)["task-row-\(report)"].firstMatch
        let timer = app.buttons["task-timer-\(report)"]
        let collapse = app.buttons["collapse-timer"]
        show(timer, in: app)
        capture("Idle short priority list at top", app)

        tap(timer)
        tap(app.buttons["focus-control-play.fill"])
        collapseTimer(collapse, in: app)
        XCTAssertTrue(timer.label.contains(language == "en" ? ", timing, " : "计时中"))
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
        XCTAssertTrue(timer.isHittable, "The scroll gesture should leave the task timer available.")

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
        let list = app.scrollViews["task-planning-scroll"].firstMatch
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
    #endif

    private func launchShortPriorityList(language: String, dark: Bool) -> XCUIApplication {
        let app = launch(language: language, dark: dark, arguments: [
            "--demo-settings", "--demo-short-priority-list", "--demo-morning",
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
