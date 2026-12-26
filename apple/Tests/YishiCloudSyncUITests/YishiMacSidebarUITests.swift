import XCTest

#if os(macOS)
import AppKit
import Vision

extension VNRecognizeTextRequest {
    func recognizeMacScreenshot(_ image: CGImage, scale: Int = 3) throws {
        // Keep the fast recognizer: the accurate model sometimes failed to load on the test Mac (PR 39). Enlarge the
        // screenshot to preserve small glyphs.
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

/// Reads the sidebar command in a View menu screenshot. The fast recognizer can misread a letter or two of a correct
/// title, so a line counts when its start is within 3 edits of the title and strictly closer to it than to the other
/// title. Show and Hide are 4 edits apart, so the wrong title still fails.
enum SidebarMenuTitle {
    static let titles = ["Show Sidebar", "Hide Sidebar"]

    static func isShown(_ title: String, in lines: [String]) -> Bool {
        guard let other = titles.first(where: { $0 != title }) else { return false }
        return lines.contains { line in
            let distance = leadingDistance(of: line, to: title)
            return distance <= 3 && distance < leadingDistance(of: line, to: other)
        }
    }

    /// The fewest edits that turn some start of the line, up to 3 characters shorter or longer, into the title.
    static func leadingDistance(of line: String, to title: String) -> Int {
        let characters = Array(line), count = title.count
        return (max(0, count - 3)...(count + 3)).map { length in
            editDistance(Array(characters.prefix(length)), Array(title))
        }.min() ?? .max
    }

    private static func editDistance(_ source: [Character], _ target: [Character]) -> Int {
        var previous = Array(0...target.count)
        for (row, character) in source.enumerated() {
            var current = [row + 1]
            for (column, other) in target.enumerated() {
                let substitution = previous[column] + (character == other ? 0 : 1)
                current.append(min(previous[column + 1] + 1, current[column] + 1, substitution))
            }
            previous = current
        }
        return previous[target.count]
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

    var taskSidebarRow: XCUIElement { mainTestWindow.descendants(matching: .any)["sidebar-tasks"].firstMatch }

    var sidebarToolbarButton: XCUIElement {
        mainTestWindow.toolbars.buttons.matching(NSPredicate(
            format: "identifier CONTAINS[c] %@ OR label CONTAINS[c] %@ OR label CONTAINS %@",
            "sidebar", "sidebar", "边栏"
        )).firstMatch
    }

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

@MainActor
extension XCTestCase {
    func runningMacUITestApplication() throws -> NSRunningApplication {
        let testBundleID = try XCTUnwrap(Bundle(for: type(of: self)).bundleIdentifier)
        let appBundleID = String(testBundleID.dropLast(".uitests".count))
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: appBundleID)
        return try XCTUnwrap(apps.first { app in
            guard app.isActive, let bundleURL = app.bundleURL else { return false }
            return (try? bundleURL.checkResourceIsReachable()) == true
        }, "The active QA application does not have a reachable bundle.")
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
        let running = try runningMacUITestApplication()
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

    func testViewMenuAndShortcutToggleSidebar() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--seed-demo", "-AppleLanguages", "(en)", "--mac-ui-test-window-width=1100"]
        app.launchMacUITest()
        defer { app.terminate() }

        let window = app.mainTestWindow
        let row = app.taskSidebarRow
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        try selectSidebarCommand(in: app, title: "Hide Sidebar", captureName: "en-view-menu-hide-sidebar")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))

        try selectSidebarCommand(in: app, title: "Show Sidebar", captureName: "en-view-menu-show-sidebar")
        XCTAssertTrue(window.exists, "Show Sidebar should leave the main window open.")
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        window.typeKey("s", modifierFlags: [.control, .command])
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        capture("en-shortcut-sidebar-hidden", element: window)
        window.typeKey("s", modifierFlags: [.control, .command])
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture("en-shortcut-sidebar-shown", element: window)
    }

    private func captureViewMenu(_ menu: XCUIElement, title: String, name: String) throws {
        let screenshot = menu.screenshot()
        capture(name, screenshot: screenshot)
        // AppKit can draw the updated title while XCTest still reports the original menu item title.
        let image = try XCTUnwrap(screenshot.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let request = VNRecognizeTextRequest()
        try request.recognizeMacScreenshot(image)
        let text = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
        XCTAssertTrue(SidebarMenuTitle.isShown(title, in: text), "View menu reads \(text)")
    }

    private func selectSidebarCommand(in app: XCUIApplication, title: String, captureName: String) throws {
        let window = app.mainTestWindow
        // A Mac with an auto-hidden menu bar exposes menu items with zero-sized frames.
        window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: 0, dy: -window.frame.minY))
            .hover()
        let viewMenu = app.menuBars.menuBarItems["View"]
        let isHittable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in viewMenu.isHittable }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [isHittable], timeout: 5), .completed, viewMenu.debugDescription)
        viewMenu.click()

        let menu = viewMenu.menus.firstMatch
        let command = menu.menuItems["toggleSidebar:"]
        XCTAssertTrue(command.waitForExistence(timeout: 5), viewMenu.debugDescription)
        XCTAssertTrue(command.isEnabled, command.debugDescription)
        try captureViewMenu(menu, title: title, name: captureName)
        command.click()
    }

    func testTimerTemporarilyHidesSidebarAndRestoresItOnClose() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--seed-demo", "--demo-task-first-today", "-AppleLanguages", "(en)"]
        app.launchMacUITest()
        defer { app.terminate() }

        let row = app.taskSidebarRow
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let timer = app.buttons["task-timer-11111111-1111-1111-1111-111111111111"]
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        timer.click()
        let close = app.buttons["collapse-timer"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        close.click()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    func testSidebarStaysInPlaceWhenTheTimerClosesWithAnAnimation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-task-first-today", "--demo-animated-timer-close", "-AppleLanguages", "(en)",
            "--mac-ui-test-window-width=1000",
        ]
        app.launchMacUITest()
        defer { app.terminate() }

        XCTAssertTrue(app.taskSidebarRow.waitForExistence(timeout: 5))
        let expected = topLayout(of: app)
        for round in 1...2 {
            app.buttons["task-timer-11111111-1111-1111-1111-111111111111"].click()
            let close = app.buttons["collapse-timer"]
            XCTAssertTrue(close.waitForExistence(timeout: 5))
            // The page that an animation replaces leaves the window about a second later.
            RunLoop.current.run(until: Date().addingTimeInterval(1.5))
            close.click()
            XCTAssertTrue(close.waitForNonExistence(timeout: 5))
            RunLoop.current.run(until: Date().addingTimeInterval(1.5))
            capture("en-after-animated-timer-\(round)", element: app.mainTestWindow)
            assertTopLayout(of: app, equals: expected)
        }
    }

    /// In full screen a hidden sidebar slides in over the page while the pointer is at the left edge.
    func testLeavingFullScreenAfterTheTimerClosesUnderASlidInSidebar() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-task-first-today", "-AppleLanguages", "(en)", "--mac-ui-test-window-width=1000",
        ]
        app.launchMacUITest()
        defer { app.terminate() }

        let window = app.mainTestWindow
        let row = app.taskSidebarRow
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let windowedFrame = window.frame
        let windowedTop = topLayout(of: app)
        for round in 1...2 {
            window.buttons[XCUIIdentifierFullScreenWindow].click()
            XCTAssertTrue(wait { window.frame.width > windowedFrame.width }, "The window should enter full screen.")
            closeTimerUnderSlidInSidebar(app)
            leaveFullScreen(app)
            XCTAssertTrue(wait { window.exists && window.frame == windowedFrame }, "The window should return from full screen.")
            XCTAssertTrue(row.waitForExistence(timeout: 5), "The sidebar should return as it was before the timer.")
            row.click()
            XCTAssertTrue(window.buttons["task-new"].waitForExistence(timeout: 5))
            capture("en-after-full-screen-\(round)", element: window)
            assertTopLayout(of: app, equals: windowedTop)
        }
    }

    private func closeTimerUnderSlidInSidebar(_ app: XCUIApplication) {
        app.buttons["task-timer-11111111-1111-1111-1111-111111111111"].click()
        let close = app.buttons["collapse-timer"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertTrue(app.taskSidebarRow.waitForNonExistence(timeout: 5))
        let corner = app.mainTestWindow.coordinate(withNormalizedOffset: .zero)
        for offset in [CGVector(dx: 300, dy: 400), CGVector(dx: 3, dy: 400), CGVector(dx: 0, dy: 402)] {
            corner.withOffset(offset).hover()
        }
        XCTAssertTrue(app.taskSidebarRow.waitForExistence(timeout: 5), "The sidebar should slide in at the left edge.")
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
    }

    /// Centers in the window, since a glass button reports a slightly different width after a page change.
    private func topLayout(of app: XCUIApplication) -> [String: CGPoint] {
        let window = app.mainTestWindow
        let items = [
            "sidebar row": app.taskSidebarRow, "sidebar button": app.sidebarToolbarButton,
            "new task": window.buttons["task-new"],
            "title": window.staticTexts.matching(NSPredicate(format: "value == %@", "Tasks")).firstMatch,
        ]
        return items.mapValues { CGPoint(x: $0.frame.midX - window.frame.minX, y: $0.frame.midY - window.frame.minY) }
    }

    private func assertTopLayout(of app: XCUIApplication, equals expected: [String: CGPoint]) {
        for (item, position) in topLayout(of: app) {
            let normal = expected[item] ?? .zero
            XCTAssertEqual(position.x, normal.x, accuracy: 4, item)
            XCTAssertEqual(position.y, normal.y, accuracy: 4, item)
        }
    }

    private func leaveFullScreen(_ app: XCUIApplication) {
        // The menu bar slides down once the pointer rests at the top edge.
        let corner = app.mainTestWindow.coordinate(withNormalizedOffset: .zero)
        corner.withOffset(CGVector(dx: 700, dy: 300)).hover()
        corner.withOffset(CGVector(dx: 700, dy: 0)).hover()
        let viewMenu = app.menuBars.menuBarItems["View"]
        XCTAssertTrue(wait { viewMenu.isHittable }, viewMenu.debugDescription)
        viewMenu.click()
        let command = viewMenu.menus.firstMatch.menuItems["toggleFullScreen:"]
        XCTAssertTrue(command.waitForExistence(timeout: 5))
        command.click()
    }

    private func wait(_ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter.wait(for: [expectation], timeout: 6) == .completed
    }

    func testUserChoicePersistsAcrossRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--seed-demo", "-AppleLanguages", "(en)"]
        app.launchMacUITest()
        defer { app.terminate() }

        let row = app.taskSidebarRow
        let toggle = app.sidebarToolbarButton
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.click()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        app.relaunchMacUITest()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.click()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.relaunchMacUITest()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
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
        let toggle = app.sidebarToolbarButton
        let row = app.taskSidebarRow
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), window.debugDescription)
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        let initialFrame = window.frame
        XCTAssertEqual(initialFrame.width, CGFloat(width), accuracy: 1)
        let compact = width == 780
        let label = "\(language)-\(dark ? "dark" : "light")-\(compact ? "minimum" : "medium")"
        let list = window.descendants(matching: .any)["planning-list"].firstMatch
        XCTAssertTrue(list.exists)
        let radar = window.descendants(matching: .any)["planning-radar"].firstMatch
        XCTAssertTrue(radar.exists)
        let hiddenRadarLeading = radar.frame.minX
        let hiddenListWidth = list.frame.width
        capture("\(label)-hidden", element: window)
        toggle.click()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        // The detail's leading edge moves by the sidebar and its one-point divider.
        XCTAssertEqual(radar.frame.minX - hiddenRadarLeading, 219, accuracy: 1)
        let footerLabels = ["Minimize Sidebar", "Expand Sidebar", "最小化边栏", "展开边栏"]
        XCTAssertFalse(window.buttons.matching(NSPredicate(format: "label IN %@", footerLabels)).firstMatch.exists)
        capture("\(label)-shown", element: window)
        if english { assertPlanningMetadata(in: window, compact: compact) }
        assertFrame(window, equals: initialFrame, label: "\(label) toolbar show")
        XCTAssertLessThan(list.frame.width, hiddenListWidth)
        toggle.click()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        assertFrame(window, equals: initialFrame, label: "\(label) toolbar hide")
        XCTAssertEqual(list.frame.width, hiddenListWidth, accuracy: 1)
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

    private func capture(_ name: String, element: XCUIElement) {
        capture(name, screenshot: element.screenshot())
    }

    private func capture(_ name: String, screenshot: XCUIScreenshot) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
