import Vision
import XCTest
#if os(iOS)
import UIKit
#endif

@MainActor
extension YishiTaskFirstUITests {
    func testInspectorEnglishLight() { captureInspector(language: "en", dark: false) }
    func testInspectorEnglishDark() { captureInspector(language: "en", dark: true) }
    func testInspectorChineseLight() { captureInspector(language: "zh-Hans", dark: false) }
    func testInspectorChineseDark() { captureInspector(language: "zh-Hans", dark: true) }

    private func captureInspector(language: String, dark: Bool) {
        let app = launch(language: language, dark: dark)
        let details = app.buttons["task-details-\(report)"]
        #if os(macOS)
        let window = app.windows.firstMatch
        let cancel = app.buttons[language == "en" ? "Cancel" : "取消"].firstMatch
        let showSidebar = app.buttons[language == "en" ? "Show Sidebar" : "显示边栏"].firstMatch
        if showSidebar.exists { tap(showSidebar) }
        resize(window, to: 720)
        activate(details)
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        resize(window, to: 720)
        capture("Inspector minimum", app)
        tap(cancel)
        resize(window, to: 1250)
        activate(details)
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        capture("Inspector wide", app)
        #else
        show(details, in: app)
        activate(details)
        XCTAssertTrue(app.buttons["task-detail-save"].waitForExistence(timeout: 5))
        capture("Task details", app)
        #endif
    }

    #if os(iOS)
    func testInspectorTitleReturnSavesEdit() throws {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let details = app.buttons["task-details-\(report)"]
        show(details, in: app)
        tap(details)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        title.typeText(" revised")
        let editedTitle = try XCTUnwrap(title.value as? String)
        XCTAssertTrue(editedTitle.contains("revised"))
        title.typeText("\n")
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        show(details, in: app)
        tap(details)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, editedTitle.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func testInspectorTitleReturnOverSelectionSavesTitle() throws {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let details = app.buttons["task-details-\(report)"]
        show(details, in: app)
        tap(details)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let originalTitle = try XCTUnwrap(title.value as? String)
        title.doubleTap()
        title.typeText("\n")
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        show(details, in: app)
        tap(details)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, originalTitle)
    }

    func testInspectorTitlePastesMultilineTextOnOneLine() throws {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let details = app.buttons["task-details-\(report)"]
        show(details, in: app)
        tap(details)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        UIPasteboard.general.string = "Buy milk\nand eggs"
        title.doubleTap()
        let paste = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Paste")).firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        let allowPaste = app.alerts.buttons["Allow Paste"].firstMatch
        if allowPaste.exists { allowPaste.tap() }
        let pasted = try XCTUnwrap(title.value as? String)
        XCTAssertTrue(pasted.contains("Buy milk and eggs"), pasted)
        tap(app.buttons["task-detail-save"].firstMatch)
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        show(details, in: app)
        tap(details)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, pasted.trimmingCharacters(in: .whitespacesAndNewlines))
        XCTAssertFalse(pasted.contains(where: \.isNewline))
    }
    #endif

    #if os(macOS)
    func testTaskInspectorKeepsPlanningUsableAtMinimumWindowWidth() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: true)
        let window = app.windows.firstMatch
        let sidebar = app.buttons["Hide Sidebar"].firstMatch
        if !sidebar.exists { tap(app.buttons["Show Sidebar"].firstMatch) }
        resize(window, to: 700)
        XCTAssertEqual(window.frame.width, 780, accuracy: 2)
        XCTAssertTrue(sidebar.exists)
        capture("Inspector narrow before opening", app)

        let details = app.buttons["task-details-\(report)"]
        tap(details)
        XCTAssertTrue(app.buttons["task-detail-save"].waitForExistence(timeout: 5))
        capture("Inspector narrow en-dark", app)
        XCTAssertFalse(sidebar.exists)
        XCTAssertGreaterThanOrEqual(window.frame.width, 862)
        assertPlanningIsVisible(in: app)
        tap(app.buttons["Cancel"].firstMatch)
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
        capture("Inspector closed sidebar restored", app)
        app.typeKey("s", modifierFlags: [.control, .command])
        XCTAssertTrue(app.buttons["Show Sidebar"].firstMatch.waitForExistence(timeout: 5))
        app.typeKey("s", modifierFlags: [.control, .command])
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
    }

    func testInspectorKeepsPlanningUsableWhenResizing() {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false)
        let window = app.windows.firstMatch
        let sidebar = app.buttons["Hide Sidebar"].firstMatch
        if !sidebar.exists { tap(app.buttons["Show Sidebar"].firstMatch) }
        resize(window, to: 1250)
        tap(app.buttons["task-details-\(report)"])
        XCTAssertTrue(app.buttons["task-detail-save"].waitForExistence(timeout: 5))
        XCTAssertTrue(sidebar.exists)
        assertPlanningIsVisible(in: app)

        let frame = window.frame
        let divider = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.width - 310, dy: frame.height / 2))
        divider.click(forDuration: 0.1, thenDragTo: divider.withOffset(CGVector(dx: -100, dy: 0)))
        resize(window, to: 700)
        XCTAssertFalse(sidebar.exists)
        assertPlanningIsVisible(in: app)
    }

    private func assertPlanningIsVisible(in app: XCUIApplication) {
        let window = app.windows.firstMatch
        let row = app.descendants(matching: .any)["task-row-\(report)"].firstMatch
        let radar = app.descendants(matching: .any)["planning-radar"].firstMatch
        let list = app.descendants(matching: .any)["planning-list"].firstMatch
        XCTAssertTrue(radar.exists && list.exists)
        XCTAssertGreaterThanOrEqual(radar.frame.union(list.frame).width + 32, 550)
        XCTAssertTrue(window.frame.contains(radar.frame))
        XCTAssertGreaterThan(radar.frame.width, 220)
        XCTAssertGreaterThanOrEqual(row.frame.minX, list.frame.minX - 1)
        XCTAssertLessThanOrEqual(row.frame.maxX, list.frame.maxX + 1)
        XCTAssertGreaterThanOrEqual(row.frame.width, 230)
        XCTAssertTrue(window.frame.contains(row.frame))
        XCTAssertTrue(app.buttons["task-timer-\(report)"].isHittable)
        let dot = app.buttons["Radar point: Finalize DynamoDB single-table design"].firstMatch
        XCTAssertTrue(dot.isHittable)
    }

    func testInspectorRendersFullSeededTitle() throws {
        let app = launch(language: "en", dark: false)
        resize(app.windows.firstMatch, to: 720)
        tap(app.buttons["task-details-\(report)"])
        try assertRenderedInspectorTitle(in: app)
    }

    private func assertRenderedInspectorTitle(in app: XCUIApplication) throws {
        let title = "Finalize DynamoDB single-table design"
        let window = app.windows.firstMatch
        let field = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, title)

        let screenshot = try XCTUnwrap(window.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let bounds = window.frame
        let region = field.frame.insetBy(dx: -2, dy: -2)
        let scale = CGFloat(screenshot.width) / bounds.width
        let crop = CGRect(
            x: (region.minX - bounds.minX) * scale, y: (region.minY - bounds.minY) * scale,
            width: region.width * scale, height: region.height * scale
        )
        let image = try XCTUnwrap(screenshot.cropping(to: crop))
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(cgImage: image).perform([request])
        let rendered = request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
        XCTAssertEqual(rendered, title)
    }

    private func resize(_ window: XCUIElement, to width: CGFloat) {
        let frame = window.frame
        let handle = window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.55))
            .withOffset(CGVector(dx: 1, dy: 0))
        handle.click(forDuration: 0.1, thenDragTo: handle.withOffset(CGVector(dx: frame.width - width, dy: 0)))
    }
    #endif
}
