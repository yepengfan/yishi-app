import XCTest

#if os(macOS)
import AppKit
import Vision

extension VNRecognizeTextRequest {
    func recognizeMacScreenshot(_ image: CGImage, scale: Int = 3) throws {
        // Vision's fast recognizer uses the CPU. Enlarge the screenshot to preserve small glyphs.
        recognitionLevel = .fast
        let bitmap = try XCTUnwrap(CGContext(
            data: nil, width: image.width * scale, height: image.height * scale, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        bitmap.interpolationQuality = .high
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: bitmap.width, height: bitmap.height))
        try VNImageRequestHandler(cgImage: XCTUnwrap(bitmap.makeImage())).perform([self])
    }
}

extension VNRecognizedTextObservation {
    static func countdownLabel(in image: CGImage, matching expectedTimes: [String]) throws -> VNRecognizedTextObservation? {
        let times = expectedTimes.filter { $0.wholeMatch(of: /[0-9]{1,3}:[0-9]{2}(:[0-9]{2})?/) != nil }
        // At 3×, Vision can read the colon in a headless dark-mode capture as a dash.
        for scale in [2, 3] {
            let request = VNRecognizeTextRequest()
            request.usesLanguageCorrection = false
            try request.recognizeMacScreenshot(image, scale: scale)
            if let label = request.results?.first(where: { observation in
                observation.topCandidates(3).contains { times.contains($0.string.filter { !$0.isWhitespace }) }
            }) {
                return label
            }
        }
        return nil
    }
}

@MainActor
extension XCUIApplication {
    var mainTestWindow: XCUIElement { windows["next-main"] }

    func launchMacUITest(startWithSidebarHidden: Bool = false) {
        launchArguments += ["--mac-ui-test", "--mac-ui-test-reset", "-NSQuitAlwaysKeepsWindows", "NO"]
        if startWithSidebarHidden { launchArguments.append("--mac-ui-test-sidebar-hidden") }
        launchAndWaitForMacWindow()
    }

    func relaunchMacUITest() {
        launchArguments.removeAll { $0 == "--mac-ui-test-reset" }
        launchAndWaitForMacWindow()
    }

    private func launchAndWaitForMacWindow() {
        // Let LaunchServices finish terminating the previous QA instance before launching again.
        if state != .notRunning && state != .unknown {
            terminate()
            XCTAssertTrue(wait(for: .notRunning, timeout: 10), "The previous QA app did not exit.")
        }
        launch()
        XCTAssertTrue(
            mainTestWindow.waitForExistence(timeout: 10), "Main window did not appear after launch (\(state))."
        )
        // A visible but inactive window can consume the first click when it comes forward.
        activate()
        XCTAssertTrue(wait(for: .runningForeground, timeout: 10), "Test app did not become active.")
    }
}
#endif

#if DEBUG && os(macOS)
@MainActor
final class YishiMacSidebarUITests: XCTestCase {
    func testEnglishLight() { verifySidebar(language: "en", dark: false) }
    func testEnglishDark() { verifySidebar(language: "en", dark: true) }
    func testChineseLight() { verifySidebar(language: "zh-Hans", dark: false) }
    func testChineseDark() { verifySidebar(language: "zh-Hans", dark: true) }

    func testSeededMacRelaunchPresentsMainWindow() {
        continueAfterFailure = false
        let app = XCUIApplication()
        for (language, appearance) in [("en", "--demo-light"), ("zh-Hans", "--demo-dark")] {
            app.launchArguments = ["--seed-demo", "--demo-task-first-today", appearance, "-AppleLanguages", "(\(language))"]
            app.launchMacUITest()
            XCTAssertTrue(app.mainTestWindow.scrollViews["task-planning-scroll"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func testReopenAfterClosingMainWindow() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--seed-demo"]
        app.launchMacUITest()
        defer { app.terminate() }
        let testBundleID = try XCTUnwrap(Bundle(for: Self.self).bundleIdentifier)
        let appBundleID = String(testBundleID.dropLast(".uitests".count))
        let running = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: appBundleID).first)
        let appURL = try XCTUnwrap(running.bundleURL)

        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.mainTestWindow.waitForNonExistence(timeout: 5))
        XCTAssertFalse(running.isTerminated)

        let reopened = try await NSWorkspace.shared.openApplication(at: appURL, configuration: .init())
        XCTAssertEqual(reopened.processIdentifier, running.processIdentifier)
        XCTAssertTrue(app.mainTestWindow.waitForExistence(timeout: 5))
        _ = try await NSWorkspace.shared.openApplication(at: appURL, configuration: .init())
        XCTAssertEqual(app.windows.matching(identifier: "next-main").count, 1)
    }

    private func verifySidebar(language: String, dark: Bool) {
        continueAfterFailure = false
        verifySidebar(language: language, dark: dark, width: 1100)
        verifySidebar(language: language, dark: dark, width: 780)
    }

    private func verifySidebar(language: String, dark: Bool, width: Int) {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-morning", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "--mac-ui-test-window-width=\(width)",
        ]
        app.launchMacUITest(startWithSidebarHidden: true)
        defer { app.terminate() }

        let window = app.mainTestWindow
        let english = language == "en"
        let show = window.buttons[english ? "Show Sidebar" : "显示边栏"].firstMatch
        let hide = window.buttons[english ? "Hide Sidebar" : "隐藏边栏"].firstMatch
        let sidebar = window.buttons[english ? "Minimize Sidebar" : "最小化边栏"].firstMatch
        guard show.waitForExistence(timeout: 5) else {
            return XCTFail("The toolbar should offer to show the sidebar.")
        }
        let initialFrame = window.frame
        XCTAssertEqual(initialFrame.width, CGFloat(width), accuracy: 1)
        let compact = width == 780
        let label = "\(language)-\(dark ? "dark" : "light")-\(compact ? "minimum" : "medium")"
        let list = window.descendants(matching: .any)["planning-list"].firstMatch
        XCTAssertTrue(list.exists)
        let hiddenListWidth = list.frame.width
        capture("\(label)-hidden", window: window)
        show.click()
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
        capture("\(label)-shown", window: window)
        if english { assertPlanningMetadata(in: window, compact: compact) }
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
