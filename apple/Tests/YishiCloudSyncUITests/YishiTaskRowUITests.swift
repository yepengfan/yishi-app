#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif
import Vision
import XCTest

extension YishiTaskFirstUITests {
    func testSecondaryPlayEnglishLight() throws { try checkSecondaryPlay(language: "en", dark: false) }
    func testSecondaryPlayEnglishDark() throws { try checkSecondaryPlay(language: "en", dark: true) }
    func testSecondaryPlayChineseLight() throws { try checkSecondaryPlay(language: "zh-Hans", dark: false) }
    func testSecondaryPlayChineseDark() throws { try checkSecondaryPlay(language: "zh-Hans", dark: true) }

    private func checkSecondaryPlay(language: String, dark: Bool) throws {
        let app = launch(language: language, dark: dark, arguments: ["--demo-scroll-candidates"])
        let suggestionPrefix = language == "en" ? "Start focusing on " : "开始专注队列 "
        let suggestions = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", suggestionPrefix))
        show(suggestions.firstMatch, in: app)
        capture("Tasks \(language) \(dark ? "dark" : "light") secondary play", app)

        let taskButtons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "task-timer-"))
        let standardButton = taskButtons.allElementsBoundByIndex.last { $0.identifier != "task-timer-\(report)" && $0.isHittable }
        let taskFrame = try XCTUnwrap(standardButton).frame
        XCTAssertEqual(suggestions.count, 2)
        for suggestion in suggestions.allElementsBoundByIndex {
            let suggestionFrame = suggestion.frame
            XCTAssertEqual(suggestionFrame.width, taskFrame.width, accuracy: 0.5)
            XCTAssertEqual(suggestionFrame.height, taskFrame.height, accuracy: 0.5)
            XCTAssertEqual(suggestionFrame.maxX, taskFrame.maxX, accuracy: 0.5)
        }
    }

    #if os(macOS)
    func testPlainTaskTitleAcceptsTypedText() throws {
        continueAfterFailure = false
        let app = launch(language: "en", dark: true)
        app.buttons["task-new"].firstMatch.click()
        let field = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.click()
        let title = "Write the weekly report"
        field.typeText(title)
        XCTAssertEqual(field.value as? String, title)

        let testBundleID = try XCTUnwrap(Bundle(for: Self.self).bundleIdentifier)
        let appBundleID = String(testBundleID.dropLast(".uitests".count))
        let running = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: appBundleID).first)
        let appURL = try XCTUnwrap(running.bundleURL)
        let bundle = try XCTUnwrap(Bundle(url: appURL))
        XCTAssertEqual(bundle.object(forInfoDictionaryKey: "NSAutoFillRequiresTextContentTypeForOneTimeCodeOnMac") as? Bool, true)
    }
    #elseif os(iOS)
    func testRecurringSubtitleFitsLargestTextSize() throws {
        let app = try assertRecurringEstimateVisible(
            size: "UICTContentSizeCategoryAccessibilityXXXL", screenshotName: "Recurring accessible subtitle"
        )
        let completion = app.buttons["task-complete-\(report)"]
        let details = app.buttons["task-details-\(report)"]
        XCTAssertLessThanOrEqual(completion.frame.maxX, details.frame.minX, "The completion circle should clear the title.")
    }

    func testRecurringSubtitleFitsLargestStandardTextSize() throws {
        try assertRecurringEstimateVisible(
            size: "UICTContentSizeCategoryXXXL", screenshotName: "Recurring large-text subtitle"
        )
    }

    @discardableResult
    private func assertRecurringEstimateVisible(size: String, screenshotName: String) throws -> XCUIApplication {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false, arguments: [
            "--demo-recurring",
            "-UIPreferredContentSizeCategoryName", size,
        ])
        let recurring = app.buttons["task-details-\(report)"]
        show(recurring, in: app)
        let list = app.scrollViews["task-planning-scroll"].firstMatch
        let tabBarTop = app.tabBars.firstMatch.frame.minY
        for _ in 0..<3 where recurring.frame.maxY > tabBarTop {
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.72))
            let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.38))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(recurring.label.contains("Weekly"))
        XCTAssertTrue(recurring.label.contains("Reminder"))
        capture(screenshotName, app)
        let screenshot = recurring.screenshot()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let image = try XCTUnwrap(UIImage(data: screenshot.pngRepresentation)?.cgImage)
        try VNImageRequestHandler(cgImage: image).perform([request])
        let visible = request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ") ?? ""
        XCTAssertTrue(visible.contains("2h 45m"), "The estimate should fit in the recurring row. Visible text: \(visible)")
        return app
    }
    #endif
}

extension YishiTaskFirstUITests {
    func assertTimerRow(
        _ row: XCUIElement, button: XCUIElement, idle: (row: CGFloat, button: CGSize), in app: XCUIApplication,
        language: String = "en"
    ) throws {
        XCTAssertEqual(row.frame.height, idle.row, accuracy: 1)
        let bounds = button.frame
        XCTAssertEqual(bounds.height, idle.button.height, accuracy: 1)
        XCTAssertEqual(bounds.width, idle.button.width, accuracy: 1)
        XCTAssertTrue(button.label.contains(language == "en" ? ", timing, " : "计时中"))
        if language == "en" { XCTAssertTrue(button.label.hasPrefix("Finalize DynamoDB single-table design")) }
        XCTAssertTrue(button.label.contains(language == "en" ? "minutes left" : "分钟"))
        XCTAssertEqual(button.value as? String ?? "", "")
        try assertTimerAccent(button, within: 0.01...0.3)

        // Check the rendered button independently of its accessibility label.
        #if os(macOS)
        let surface = app.mainTestWindow
        #else
        let surface = app.windows.firstMatch
        #endif
        let frame = surface.frame
        let screenshot = surface.screenshot().image
        #if os(macOS)
        let image = try XCTUnwrap(screenshot.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #else
        let image = try XCTUnwrap(screenshot.cgImage)
        #endif
        let region = bounds.insetBy(dx: -2, dy: -2).intersection(frame)
        let xScale = CGFloat(image.width) / frame.width
        let yScale = CGFloat(image.height) / frame.height
        let pixels = CGRect(
            x: (region.minX - frame.minX) * xScale, y: (region.minY - frame.minY) * yScale,
            width: region.width * xScale, height: region.height * yScale
        )
        let cropped = try XCTUnwrap(image.cropping(to: pixels))
        let request = VNRecognizeTextRequest()
        request.usesLanguageCorrection = false
        #if os(macOS)
        try request.recognizeMacScreenshot(cropped)
        #else
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(cgImage: cropped).perform([request])
        #endif
        let label = request.results?.first {
            #if os(macOS)
            $0.topCandidates(3).contains { candidate in
                candidate.string.filter { !$0.isWhitespace }.wholeMatch(of: /[0-9]{1,3}:[0-9]{2}(:[0-9]{2})?/) != nil
            }
            #else
            $0.topCandidates(1).contains { $0.string.wholeMatch(of: /[0-9]{1,3}:[0-9]{2}(:[0-9]{2})?/) != nil }
            #endif
        }
        XCTAssertNil(label, "The timer row shows a countdown in \(bounds)")
    }

    #if os(iOS)
    func assertTabBarMinimizes(in app: XCUIApplication, mini: XCUIElement, collapse: XCUIElement) {
        let bar = app.tabBars.firstMatch
        let selectedTab = bar.buttons.element(boundBy: 0)
        let expandedY = selectedTab.frame.midY
        XCTAssertGreaterThan(expandedY - mini.frame.midY, 28)
        scrollTasks(in: app, towardEnd: true)
        let inline = NSPredicate { _, _ in
            selectedTab.isHittable && mini.isHittable && abs(selectedTab.frame.midY - mini.frame.midY) < 20
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: inline, object: nil)], timeout: 5),
                       .completed)
        capture("24 Running Tasks with minimized timer bar", app)
        tap(mini)
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].waitForExistence(timeout: 5))
        collapseTimer(collapse, in: app)
        scrollTasks(in: app, towardEnd: false)
        capture("25 Tab bar after the return scroll", app)
        tap(selectedTab)
        let queue = bar.buttons.matching(NSPredicate(format: "label IN %@", ["Queue", "队列"])).firstMatch
        let settings = bar.buttons.matching(NSPredicate(format: "label IN %@", ["Settings", "设置"])).firstMatch
        let expanded = NSPredicate { _, _ in
            selectedTab.frame.midY - mini.frame.midY > 28 && queue.isHittable && settings.isHittable
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: expanded, object: nil)], timeout: 5),
                       .completed)
    }

    private func scrollTasks(in app: XCUIApplication, towardEnd: Bool) {
        let list = app.scrollViews["task-planning-scroll"].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        let lower = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68))
        let upper = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        (towardEnd ? lower : upper).press(
            forDuration: 0.1, thenDragTo: towardEnd ? upper : lower,
            withVelocity: towardEnd ? .slow : .fast, thenHoldForDuration: 0
        )
    }
    #endif

    #if os(iOS)
    func testTimerCollapseFromMiddleAndLowerScreen() {
        let app = launch(language: "en", dark: false)
        let rowTimer = app.buttons["task-timer-\(report)"]
        let mini = app.buttons["mini-timer-open"].firstMatch
        let collapse = app.buttons["collapse-timer"]
        let pause = app.buttons["focus-control-pause.fill"]
        scrollTasks(in: app, towardEnd: true)
        XCTAssertEqual(app.tabBars.firstMatch.buttons.count, 3)
        XCTAssertFalse(mini.exists)
        scrollTasks(in: app, towardEnd: false)
        show(rowTimer, in: app)
        tap(rowTimer)
        assertCalendarRibbonScrolls(in: app, collapse: collapse)
        tap(app.buttons["focus-control-play.fill"])
        XCTAssertTrue(pause.waitForExistence(timeout: 5))

        dragTimer(in: app, from: 0.48, to: 0.52)
        XCTAssertTrue(collapse.isHittable)
        XCTAssertTrue(pause.isHittable)
        dragTimer(in: app, from: 0.48, to: 0.93)
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5))
        XCTAssertTrue(mini.waitForExistence(timeout: 5))

        tap(mini)
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        dragTimer(in: app, from: 0.71, to: 0.96, velocity: .fast)
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5))
        XCTAssertTrue(mini.waitForExistence(timeout: 5))

        show(rowTimer, in: app)
        tap(rowTimer)
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        collapseTimer(collapse, in: app)
        XCTAssertTrue(mini.isHittable)
    }

    func dragTimer(in app: XCUIApplication, from startY: Double, to endY: Double, velocity: XCUIGestureVelocity = .slow) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: startY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: endY))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: velocity, thenHoldForDuration: 0)
    }

    private func assertCalendarRibbonScrolls(in app: XCUIApplication, collapse: XCUIElement) {
        XCTAssertTrue(collapse.waitForExistence(timeout: 5))
        let ribbonY = (collapse.frame.midY - app.frame.minY) / app.frame.height
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.76, dy: ribbonY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.26, dy: ribbonY))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
        let returnToNow = app.buttons["Return to Now"]
        XCTAssertTrue(returnToNow.waitForExistence(timeout: 5))
        XCTAssertTrue(collapse.isHittable)
        tap(returnToNow)
        XCTAssertTrue(returnToNow.waitForNonExistence(timeout: 5))
    }
    #endif
}
