import XCTest

#if DEBUG
@MainActor
final class YishiRadarUITests: YishiStepTestCase {
    private let first = "11111111-1111-1111-1111-111111111111"
    private let future = "22222222-2222-2222-2222-222222222222"

    /// Every way to close or replace a callout. Each step starts without a callout, and the last one of a fixture may
    /// scroll the list.
    func testWaysToDismissAndReplaceACallout() {
        var plain: XCUIApplication?
        let startPlain = { self.launch() }
        step("Tap on the empty radar", in: &plain, start: startPlain) { app in
            let callout = inspectFirstDot(in: app)
            activate(app.staticTexts["Normal"].firstMatch)
            XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
        }
        step("Tap outside the radar", in: &plain, start: startPlain) { app in
            let callout = inspectFirstDot(in: app)
            let header = app.descendants(matching: .any)["task-priority-header"].firstMatch
            XCTAssertTrue(header.waitForExistence(timeout: 5), app.debugDescription)
            let heading = header.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            #if os(macOS)
            heading.click()
            #else
            heading.tap()
            #endif
            XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
        }
        #if os(macOS)
        step("Escape", in: &plain, start: startPlain) { app in
            let callout = inspectFirstDot(in: app)
            app.typeKey(.escape, modifierFlags: [])
            XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
        }
        #endif
        step("Open the Completed section", in: &plain, start: startPlain) { app in
            let callout = inspectFirstDot(in: app)
            #if os(macOS)
            let completed = app.disclosureTriangles["Completed · 1"].firstMatch
            XCTAssertTrue(completed.waitForExistence(timeout: 5))
            completed.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 26, dy: 6)).click()
            #else
            activate(app.buttons["Completed · 1"].firstMatch)
            #endif
            let restoredTask = app.buttons
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "task-restore-")).firstMatch
            XCTAssertTrue(restoredTask.waitForExistence(timeout: 5))
            XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
        }

        var overlap: XCUIApplication?
        let startOverlap = { self.launch(radarFixture: "--demo-radar-overlap") }
        step("Another dot replaces the callout and the same dot closes it", in: &overlap, start: startOverlap) { app in
            let firstCallout = inspectFirstDot(in: app)
            let otherDot = dot(future, in: app)
            let otherCallout = app.buttons["radar-callout-\(future)"]
            activate(otherDot)
            XCTAssertTrue(firstCallout.waitForNonExistence(timeout: 2))
            XCTAssertTrue(otherCallout.waitForExistence(timeout: 2))
            activate(otherDot)
            XCTAssertTrue(otherCallout.waitForNonExistence(timeout: 2))
            activate(dot(first, in: app))
            XCTAssertTrue(firstCallout.waitForExistence(timeout: 2))
            activate(dot(first, in: app))
            XCTAssertTrue(firstCallout.waitForNonExistence(timeout: 2))
        }
        step("A tap on the callout keeps its row highlighted", in: &overlap, start: startOverlap) { app in
            activate(dot(future, in: app))
            let callout = app.buttons["radar-callout-\(future)"]
            let row = app.buttons["task-details-\(future)"]
            activate(callout)
            let visible = NSPredicate { _, _ in row.exists && row.isHittable && row.isSelected }
            let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: visible, object: nil)], timeout: 5)
            XCTAssertEqual(result, .completed)
            XCTAssertTrue(callout.exists)
        }
    }

    func testScrollingListDismissesCallout() {
        let app = launch(longList: true)
        activate(dot(future, in: app))
        let callout = app.buttons["radar-callout-\(future)"]
        XCTAssertTrue(callout.waitForExistence(timeout: 2))
        let row = app.buttons["task-details-\(future)"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let visible = NSPredicate { _, _ in row.isHittable && row.isSelected }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: visible, object: nil)], timeout: 5)
        XCTAssertEqual(result, .completed)
        let list = app.taskPlanningList
        let originalY = row.frame.minY
        #if os(macOS)
        list.scroll(byDeltaX: 0, deltaY: 380)
        #else
        list.swipeDown()
        #endif
        XCTAssertTrue(!row.isHittable || row.frame.minY > originalY + 20, "The list should move.")
        XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
    }

    func testCalloutMovesAboveWhenDotBlocksBelow() {
        let app = launch(radarFixture: "--demo-radar-overlap")
        let firstCallout = inspectFirstDot(in: app)
        let neighbor = dot(future, in: app)
        XCTAssertLessThanOrEqual(firstCallout.frame.maxY, dot(first, in: app).frame.minY)
        XCTAssertFalse(firstCallout.frame.intersects(neighbor.frame))
        attachPage("placement-light", app)
        activate(neighbor)
        XCTAssertTrue(app.buttons["radar-callout-\(future)"].waitForExistence(timeout: 2))
        XCTAssertTrue(firstCallout.waitForNonExistence(timeout: 2))
        attachPage("neighbor-selected-light", app)
    }

    func testCrowdedCalloutDismissesAndRevealsDotInDarkMode() {
        let app = launch(dark: true, radarFixture: "--demo-radar-crowded")
        let neighbor = dot(future, in: app)
        let neighborFrame = neighbor.frame
        let callout = inspectFirstDot(in: app)
        XCTAssertTrue(callout.frame.intersects(neighborFrame))
        XCTAssertTrue(neighbor.waitForNonExistence(timeout: 2))
        attachPage("crowded-dark", app)

        activate(callout)
        XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
        XCTAssertTrue(neighbor.waitForExistence(timeout: 2))
        attachPage("crowded-dismissed-dark", app)

        _ = inspectFirstDot(in: app)
        activate(app.staticTexts["Normal"].firstMatch)
        XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
        activate(neighbor)
        XCTAssertTrue(app.buttons["radar-callout-\(future)"].waitForExistence(timeout: 2))
    }

    #if os(iOS)
    func testTallCalloutKeepsSelectedDotVisible() {
        assertTallCalloutKeepsSelectedDotVisible(language: "en")
    }

    func testTallChineseCalloutKeepsSelectedDotVisible() {
        assertTallCalloutKeepsSelectedDotVisible(language: "zh-Hans")
    }

    private func assertTallCalloutKeepsSelectedDotVisible(language: String) {
        let app = launch(language: language, dark: language != "en", radarFixture: "--demo-radar-large-text", extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        let selectedDot = dot(first, in: app)
        let quadrant = app.staticTexts[language == "en" ? "Normal" : "普通"].firstMatch
        let positionInPlot = selectedDot.frame.midY - quadrant.frame.midY
        attachPage("accessibility-\(language)-before", app)
        let callout = inspectFirstDot(in: app)
        // The callout keeps two lines of details at every text size. The row below it has all of them.
        attachPage("accessibility-\(language)-callout", app, allowing: .cutText)
        // The radar scrolls with the list at this text size, so revealing the row must not hide the new callout.
        XCTAssertTrue(selectedDot.exists && selectedDot.isHittable)
        XCTAssertTrue(callout.isHittable)
        XCTAssertFalse(callout.frame.intersects(selectedDot.frame))
        XCTAssertEqual(selectedDot.frame.midY - quadrant.frame.midY, positionInPlot, accuracy: 1)
        guard language != "en" else { return }
        // A held dot has a menu only at the accessibility text sizes. The Chinese pass opens it for its words.
        selectedDot.press(forDuration: 0.65)
        XCTAssertTrue(app.buttons["重要"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["普通"].firstMatch.exists)
        attachPage("accessibility-\(language)-importance-menu", app)
    }
    #endif

    func testEnglishLight() { capture(language: "en", dark: false) }
    func testChineseDark() { capture(language: "zh-Hans", dark: true) }

    private func capture(language: String, dark: Bool) {
        let app = launch(language: language, dark: dark)
        let callout = inspectFirstDot(in: app)
        XCTAssertFalse(callout.frame.intersects(dot(first, in: app).frame))
        let name = "\(language)-\(dark ? "dark" : "light")"
        attachPage("\(name)-callout", app)

        let label = language == "en" ? "Completed · 1" : "已完成 · 1 项"
        let list = app.taskPlanningList
        #if os(macOS)
        let completed = app.disclosureTriangles[label].firstMatch
        #else
        let completed = app.buttons[label].firstMatch
        #endif
        XCTAssertTrue(completed.exists && list.exists)
        let blankY = completed.frame.maxY - list.frame.minY + 30
        XCTAssertLessThan(blankY, list.frame.height)
        let blank = list.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: list.frame.width / 2, dy: blankY))
        #if os(macOS)
        blank.click()
        #else
        blank.tap()
        #endif
        XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
        attachPage("\(name)-dismissed", app)
    }

    private func launch(
        language: String = "en", dark: Bool = false, longList: Bool = false, radarFixture: String? = nil,
        extraArguments: [String] = []
    ) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-later", "--demo-later-reset", "-planning.radarExpanded", "YES",
            dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ]
        if longList { app.launchArguments.append("--demo-later-long-list") }
        if let radarFixture { app.launchArguments.append(radarFixture) }
        app.launchArguments += extraArguments
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
    }

    private func inspectFirstDot(in app: XCUIApplication) -> XCUIElement {
        let callout = app.buttons["radar-callout-\(first)"]
        activate(dot(first, in: app))
        XCTAssertTrue(callout.waitForExistence(timeout: 2))
        return callout
    }

    private func dot(_ id: String, in app: XCUIApplication) -> XCUIElement {
        let point = app.descendants(matching: .any)["radar-task-\(id)"].firstMatch
        XCTAssertTrue(point.waitForExistence(timeout: 5))
        return point
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 5))
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }
}
#endif
