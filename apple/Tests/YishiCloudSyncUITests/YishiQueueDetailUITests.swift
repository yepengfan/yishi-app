#if os(macOS)
import AppKit
#endif
import XCTest

#if DEBUG
@MainActor
final class YishiQueueDetailUITests: XCTestCase {
    private let first = "B1000002-0000-0000-0000-000000000002"
    private let second = "B1000021-0000-0000-0000-000000000021"
    private let third = "B1000022-0000-0000-0000-000000000022"

    #if os(iOS)
    func testEnglishLight() throws { try verifyPhone(language: "en", dark: false) }
    func testChineseDark() throws { try verifyPhone(language: "zh-Hans", dark: true) }

    func testActiveItemDoesNotExposeSwipeDelete() {
        let app = launch(active: true)
        defer { app.terminate() }
        let collapse = app.buttons["collapse-timer"]
        XCTAssertTrue(collapse.waitForExistence(timeout: 5))
        collapse.tap()
        let reading = app.buttons["Open queue Reading"]
        for _ in 0..<4 where !reading.isHittable { app.swipeUp() }
        XCTAssertTrue(reading.isHittable)
        reading.tap()

        let activeItem = item(first, in: app)
        XCTAssertTrue(activeItem.waitForExistence(timeout: 5))
        swipe(activeItem, in: app, to: 0.49)
        XCTAssertFalse(app.buttons["Delete"].exists)
        swipe(activeItem, in: app, to: 0.04)
        XCTAssertTrue(activeItem.exists)

        let pending = item(second, in: app)
        swipe(pending, in: app, to: 0.49)
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 3))
    }

    private func verifyPhone(language: String, dark: Bool) throws {
        let app = launch(language: language, dark: dark)
        defer { app.terminate() }
        let head = item(first, in: app)
        let promoted = item(second, in: app)
        let english = language == "en"
        let variant = "\(language)-\(dark ? "dark" : "light")"
        let upNext = english ? "Up Next" : "队头"
        let delete = app.buttons[english ? "Delete" : "删除"]
        XCTAssertTrue(head.waitForExistence(timeout: 5))
        XCTAssertTrue(promoted.isHittable)
        capture("\(variant)-queue-list", in: app)
        if !english {
            promoted.tap()
            XCTAssertTrue(editor(in: app).waitForExistence(timeout: 5))
            capture("\(variant)-queue-editor", in: app)
            app.buttons["queue-item-cancel"].tap()
            XCTAssertTrue(editor(in: app).waitForNonExistence(timeout: 5))
            XCTAssertTrue(head.label.contains(upNext), head.label)
            // The first row has its play button where the swipe starts.
            swipe(promoted, in: app, to: 0.49)
            XCTAssertTrue(delete.waitForExistence(timeout: 3))
            attachPage("\(variant)-queue-swipe-delete", app, allowing: .cutText)
            return
        }

        promoted.press(forDuration: 0.7)
        XCTAssertFalse(app.buttons[english ? "Move Up" : "上移"].exists)
        XCTAssertFalse(delete.exists)
        XCTAssertFalse(editor(in: app).exists)
        XCTContext.runActivity(named: "\(variant)-queue-drag") { _ in
            move(promoted, above: head)
        }
        assertPromoted(promoted, above: head, upNext: upNext)

        promoted.tap()
        let title = editor(in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let original = try XCTUnwrap(title.value as? String)
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        title.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.count) + "Design notes")
        let notes = app.descendants(matching: .any)["queue-item-notes"].firstMatch
        notes.tap()
        notes.typeText("Read chapter five.")
        app.buttons["queue-item-save"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        promoted.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, "Design notes")
        XCTAssertEqual(notes.value as? String, "Read chapter five.")
        capture("\(variant)-queue-editor", in: app)
        app.buttons["queue-item-cancel"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))

        swipe(head, in: app, to: 0.49)
        XCTAssertTrue(delete.waitForExistence(timeout: 3))
        capture("\(variant)-queue-swipe-delete", in: app)
        delete.tap()
        XCTAssertTrue(head.waitForNonExistence(timeout: 5))

        let fullSwipe = item(third, in: app)
        XCTAssertTrue(fullSwipe.isHittable)
        swipe(fullSwipe, in: app, to: 0.04)
        XCTAssertTrue(fullSwipe.waitForNonExistence(timeout: 5))
    }

    private func swipe(_ item: XCUIElement, in app: XCUIApplication, to endFraction: CGFloat) {
        let y = (item.frame.midY - app.frame.minY) / app.frame.height
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.86, dy: y))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: endFraction, dy: y))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
    }
    #else
    func testMacQueueOverviewKeepsTheAlphabetGutterClear() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-tab=queue", "--demo-light", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
        ]
        app.launchMacUITest()

        let reading = app.buttons["打开队列 读书"]
        let window = app.mainTestWindow
        XCTAssertTrue(reading.waitForExistence(timeout: 5))
        reading.assertHittable()
        let list = try XCTUnwrap(window.scrollViews.allElementsBoundByIndex.first { $0.frame.contains(reading.frame) })
        capture("Mac Chinese Queue overview", in: app)

        // AppKit does not expose SwiftUI's section letters in the accessibility tree.
        let gutter = CGRect(
            x: list.frame.minX + 6, y: list.frame.minY + 12,
            width: reading.frame.minX - list.frame.minX - 18, height: reading.frame.midY - list.frame.minY
        )
        try assertClearGutter(gutter, in: window)
    }

    private func assertClearGutter(_ gutter: CGRect, in window: XCUIElement) throws {
        let frame = window.frame
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: window.screenshot().pngRepresentation))
        let scale = CGFloat(bitmap.pixelsWide) / frame.width
        let pixels = gutter.offsetBy(dx: -frame.minX, dy: -frame.minY)
            .applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        XCTAssertFalse(pixels.isEmpty)
        for y in Int(pixels.minY)..<Int(pixels.maxY) {
            for x in Int(pixels.minX)..<Int(pixels.maxX) {
                if let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), color.redComponent < 0.7 {
                    XCTFail("The Queue overview draws visible ink in the left gutter at (\(x), \(y)).")
                    return
                }
            }
        }
    }

    func testMacReorderAndEditSelectedItem() {
        let app = launch()
        defer { app.terminate() }
        let head = item(first, in: app)
        let promoted = item(second, in: app)
        let title = editor(in: app)
        XCTAssertTrue(promoted.waitForExistence(timeout: 5))
        move(promoted, above: head)
        assertPromoted(promoted, above: head, upNext: "Up Next")

        promoted.click()
        XCTAssertFalse(title.exists)
        capture("mac-queue-selected", in: app)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        capture("mac-queue-editor", in: app)
        app.buttons["queue-item-cancel"].click()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))

        head.doubleClick()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, "Designing Data-Intensive Applications, Chapter 7")
    }

    func testMacDeleteKeyProtectsActiveItem() {
        let app = launch(active: true)
        defer { app.terminate() }
        let collapse = app.buttons["collapse-timer"]
        XCTAssertTrue(collapse.waitForExistence(timeout: 5))
        collapse.click()
        let activeItem = item(first, in: app)
        XCTAssertTrue(activeItem.waitForExistence(timeout: 5))
        activeItem.click()
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(activeItem.exists)

        let pending = item(second, in: app)
        pending.click()
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(pending.waitForNonExistence(timeout: 5))
        XCTAssertTrue(activeItem.exists)
    }
    #endif

    private func launch(language: String = "en", dark: Bool = false, active: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-tab=queue", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
        ]
        if active { app.launchArguments.append("--demo-focus-queue") }
        #if os(macOS)
        app.launchArguments.append("--demo-open-queue-detail")
        app.launchMacUITest()
        #else
        if !active { app.launchArguments.append("--demo-open-queue-detail") }
        app.launchArguments.append("--demo-no-live-activity")
        app.launch()
        #endif
        return app
    }

    private func item(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["queue-item-details-\(id)"].firstMatch
    }

    private func editor(in app: XCUIApplication) -> XCUIElement {
        app.textFields["queue-item-title"]
    }

    private func move(_ item: XCUIElement, above head: XCUIElement) {
        // Aim inside the upper half of the current head so the native drop lands before it.
        let source = item.coordinate(withNormalizedOffset: CGVector(dx: 0.46, dy: 0.5))
        let destination = head.coordinate(withNormalizedOffset: CGVector(dx: 0.46, dy: 0.12))
        #if os(iOS)
        source.press(forDuration: 0.65, thenDragTo: destination, withVelocity: .slow, thenHoldForDuration: 2.5)
        #else
        // Give the native insertion indicator time to follow the pointer before releasing the row.
        source.click(forDuration: 0.15, thenDragTo: destination, withVelocity: .slow, thenHoldForDuration: 1)
        #endif
    }

    private func assertPromoted(_ item: XCUIElement, above head: XCUIElement, upNext: String) {
        let moved = NSPredicate { _, _ in item.frame.midY < head.frame.midY && item.label.contains(upNext) }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: moved, object: nil)], timeout: 5)
        XCTAssertEqual(result, .completed, "The moved item should appear above the old head and carry \(upNext).")
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        attachPage(name, app)
    }
}
#endif
