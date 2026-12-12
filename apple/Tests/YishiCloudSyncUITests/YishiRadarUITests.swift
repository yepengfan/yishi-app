import XCTest

#if DEBUG
@MainActor
final class YishiRadarUITests: XCTestCase {
    private let first = "11111111-1111-1111-1111-111111111111"
    private let future = "22222222-2222-2222-2222-222222222222"

    func testTapEmptyRadarBackgroundDismissesCallout() {
        let app = launch()
        let callout = inspectFirstDot(in: app)
        activate(app.staticTexts["Q4"].firstMatch)
        XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
    }

    func testTapOutsideRadarDismissesCallout() {
        let app = launch()
        let callout = inspectFirstDot(in: app)
        let title = "Priority order"
        let header = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", title, title)
        ).firstMatch
        activate(header)
        XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
    }

    func testTapDisclosureDismissesCalloutAndExpandsSection() {
        let app = launch()
        let callout = inspectFirstDot(in: app)
        #if os(macOS)
        let completed = app.disclosureTriangles["Completed · 1"].firstMatch
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
        completed.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 26, dy: 6)).click()
        #else
        activate(app.buttons["Completed · 1"].firstMatch)
        #endif
        let restoredTask = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "task-restore-")).firstMatch
        XCTAssertTrue(restoredTask.waitForExistence(timeout: 5))
        XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
    }

    func testScrollingListDismissesCallout() {
        let app = launch(longList: true)
        activate(dot(future, in: app))
        XCTAssertTrue(app.buttons["task-details-\(future)"].waitForExistence(timeout: 5))
        let callout = inspectFirstDot(in: app)
        let list = app.scrollViews["task-planning-scroll"].firstMatch
        let row = app.buttons["task-details-\(first)"]
        let originalY = row.frame.minY
        #if os(macOS)
        list.scroll(byDeltaX: 0, deltaY: -380)
        #else
        list.swipeUp()
        #endif
        XCTAssertTrue(!row.isHittable || row.frame.minY < originalY - 20, "The list should move.")
        XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
    }

    func testAnotherDotReplacesCalloutAndSameDotTogglesItOff() {
        let app = launch()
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

    func testTappingCalloutKeepsMatchingRowHighlighted() {
        let app = launch(longList: true)
        activate(dot(future, in: app))
        let callout = app.buttons["radar-callout-\(future)"]
        let row = app.buttons["task-details-\(future)"]
        activate(callout)
        let visible = NSPredicate { _, _ in row.exists && row.isHittable && row.isSelected }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: visible, object: nil)], timeout: 5)
        XCTAssertEqual(result, .completed)
        XCTAssertTrue(callout.exists)
    }

    #if os(macOS)
    func testEscapeDismissesCallout() {
        let app = launch()
        let callout = inspectFirstDot(in: app)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(callout.waitForNonExistence(timeout: 2))
    }
    #endif

    func testEnglishLight() { capture(language: "en", dark: false) }
    func testEnglishDark() { capture(language: "en", dark: true) }
    func testChineseLight() { capture(language: "zh-Hans", dark: false) }
    func testChineseDark() { capture(language: "zh-Hans", dark: true) }

    private func capture(language: String, dark: Bool) {
        let app = launch(language: language, dark: dark)
        let callout = inspectFirstDot(in: app)
        XCTAssertGreaterThanOrEqual(callout.frame.minY, dot(first, in: app).frame.maxY)
        let name = "\(language)-\(dark ? "dark" : "light")"
        attachScreenshot("\(name)-callout", app: app)

        let label = language == "en" ? "Completed · 1" : "已完成 · 1 项"
        let list = app.scrollViews["task-planning-scroll"].firstMatch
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
        attachScreenshot("\(name)-dismissed", app: app)
    }

    private func attachScreenshot(_ name: String, app: XCUIApplication) {
        #if os(macOS)
        let screenshot = app.windows.firstMatch.screenshot()
        #else
        let screenshot = app.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launch(language: String = "en", dark: Bool = false, longList: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-later", "--demo-later-reset", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ]
        if longList { app.launchArguments.append("--demo-later-long-list") }
        app.launch()
        #if os(macOS)
        let window = app.windows.firstMatch
        let frame = window.frame
        if frame.minX > 250 || frame.minY > 250 {
            let titleBar = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 72, dy: 10))
            let destination = titleBar.withOffset(CGVector(dx: 80 - frame.minX, dy: 80 - frame.minY))
            titleBar.click(forDuration: 0.1, thenDragTo: destination)
        }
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
