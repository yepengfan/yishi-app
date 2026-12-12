import XCTest

#if DEBUG && os(macOS)
@MainActor
final class YishiMacSidebarUITests: XCTestCase {
    func testEnglishLight() { verifySidebar(language: "en", dark: false) }
    func testEnglishDark() { verifySidebar(language: "en", dark: true) }
    func testChineseLight() { verifySidebar(language: "zh-Hans", dark: false) }
    func testChineseDark() { verifySidebar(language: "zh-Hans", dark: true) }

    private func verifySidebar(language: String, dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-macSidebarState", "hiddenFull",
        ]
        app.launch()
        defer { app.terminate() }

        let window = app.windows.firstMatch
        let english = language == "en"
        let show = window.buttons[english ? "Show Sidebar" : "显示边栏"].firstMatch
        let hide = window.buttons[english ? "Hide Sidebar" : "隐藏边栏"].firstMatch
        let sidebar = window.buttons[english ? "Minimize Sidebar" : "最小化边栏"].firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        if hide.exists { hide.click() }
        guard show.waitForExistence(timeout: 5) else {
            return XCTFail("The toolbar should offer to show the sidebar.")
        }
        let frame = window.frame
        let titleBar = window.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.025))
        let position = titleBar.withOffset(CGVector(dx: 360 - frame.minX, dy: 80 - frame.minY))
        titleBar.click(forDuration: 0.1, thenDragTo: position)

        for (size, targetWidth) in [("medium", 1100.0), ("minimum", 500.0)] {
            let width = window.frame.width
            let edge = window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.55))
                .withOffset(CGVector(dx: 1, dy: 0))
            let destination = edge.withOffset(CGVector(dx: width - targetWidth, dy: 0))
            edge.click(forDuration: 0.1, thenDragTo: destination)
            let initialFrame = window.frame
            if size == "minimum" {
                XCTAssertEqual(initialFrame.width, 780, accuracy: 1)
            } else {
                XCTAssertTrue((1000...1200).contains(initialFrame.width), "Expected a medium-width frame, got \(initialFrame).")
            }
            let label = "\(language)-\(dark ? "dark" : "light")-\(size)"
            let list = window.descendants(matching: .any)["planning-list"].firstMatch
            XCTAssertTrue(list.exists)
            let hiddenListWidth = list.frame.width
            capture("\(label)-hidden", window: window)
            show.click()
            XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
            capture("\(label)-shown", window: window)
            if english { assertPlanningMetadata(in: window, compact: size == "minimum") }
            assertFrame(window, equals: initialFrame, label: "\(label) toolbar show")
            XCTAssertLessThan(list.frame.width, hiddenListWidth)
            hide.click()
            XCTAssertTrue(sidebar.waitForNonExistence(timeout: 5))
            assertFrame(window, equals: initialFrame, label: "\(label) toolbar hide")
            XCTAssertEqual(list.frame.width, hiddenListWidth, accuracy: 1)

            app.typeKey("s", modifierFlags: [.control, .command])
            XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
            assertFrame(window, equals: initialFrame, label: "\(label) shortcut show")
            app.typeKey("s", modifierFlags: [.control, .command])
            XCTAssertTrue(sidebar.waitForNonExistence(timeout: 5))
            assertFrame(window, equals: initialFrame, label: "\(label) shortcut hide")
        }
    }

    private func assertPlanningMetadata(in window: XCUIElement, compact: Bool) {
        for name in ["Audio Podcasts", "English Listening"] {
            let chip = window.staticTexts[name].firstMatch
            guard chip.exists else {
                XCTFail("Missing queue chip: \(name)")
                continue
            }
            XCTAssertLessThanOrEqual(chip.frame.height, 16, "Queue chips should remain on one line.")
        }
        let budget = window.staticTexts["25m left today"].firstMatch
        XCTAssertEqual(budget.exists, !compact, "Only show the full budget phrase when it fits.")
        let axis = window.staticTexts["Horizontal axis: time remaining"].firstMatch
        XCTAssertEqual(axis.exists, !compact, "The radar header should keep its summary on one line.")
    }

    private func assertFrame(_ window: XCUIElement, equals expected: CGRect, label: String) {
        let actual = window.frame
        print("\(label) expected \(expected), measured \(actual)")
        XCTAssertEqual(actual, expected, label)
    }

    private func capture(_ name: String, window: XCUIElement) {
        let attachment = XCTAttachment(screenshot: window.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
