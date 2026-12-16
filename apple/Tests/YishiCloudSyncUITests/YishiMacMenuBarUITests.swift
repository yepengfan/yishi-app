#if os(macOS)
import CoreGraphics
#endif
import XCTest

#if DEBUG && os(macOS)
@MainActor
final class YishiMacMenuBarUITests: XCTestCase {
    private enum State: String, CaseIterable {
        case idle, focusing, rest = "break", breakOver = "break-over", overrun, empty

        var time: String? {
            switch self {
            case .idle, .empty: nil
            case .focusing: "19:00"
            case .rest: "04:12"
            case .breakOver: "00:00"
            case .overrun: "03:20"
            }
        }
    }

    private let first = "11111111-1111-1111-1111-111111111111"
    private let nextRow = "22222222-2222-2222-2222-222222222222"

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testStopRecordsPartialAndCompletedBlocks() {
        for (state, effort) in [(State.focusing, "20 partial minutes"), (.overrun, "3 completed blocks")] {
            let app = launch(state)
            defer { app.terminate() }
            openPanel(app)
            button("menu-timer-stop", in: app).click()
            XCTAssertTrue(element("menu-timer-readout", in: app).waitForNonExistence(timeout: 3))
            XCTAssertEqual(element("menu-next-title", in: app).label, "Quarterly review report")
            let dots = element("task-effort-summary", in: panel(in: app))
            XCTAssertTrue((dots.value as? String ?? "").contains(effort), dots.debugDescription)
        }
    }

    func testStepUndoAndLastStepConfirmation() {
        let app = launch(.focusing)
        defer { app.terminate() }
        openPanel(app)
        let current = button("focus-current-step", in: app)
        XCTAssertTrue(current.label.contains("Write the first draft"))
        current.click()
        button("task-step-undo", in: app).pressCompletionUndo()
        XCTAssertTrue(current.label.contains("Write the first draft"))
        XCTAssertEqual(element("menu-timer-readout", in: app).label, "19:00")

        current.click()
        XCTAssertTrue(current.label.contains("Ask a colleague to review"))
        current.click()
        let confirmation = button("Complete Task", in: app)
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["All steps done"].exists)
        confirmation.click()
        openPanel(app)
        XCTAssertTrue(element("menu-timer-readout", in: app).waitForNonExistence(timeout: 3))
        XCTAssertFalse(element("menu-task-row-\(first)", in: app).exists)
        XCTAssertNotEqual(element("menu-next-title", in: app).label, "Quarterly review report")
    }

    func testRowStartAndCompleteWithCircle() {
        let app = launch(.idle)
        defer { app.terminate() }
        openPanel(app)
        XCTAssertEqual(element("menu-today-heading", in: app).label, "Today · 7")
        let start = button("menu-task-start-\(nextRow)", in: app)
        element("menu-today-heading", in: app).hover()
        XCTAssertFalse(start.exists)
        button("menu-task-complete-\(nextRow)", in: app).hover()
        XCTAssertTrue(start.waitForExistence(timeout: 3))
        start.click()
        XCTAssertTrue(element("menu-current-title", in: app).waitForExistence(timeout: 3))
        XCTAssertFalse(element("menu-task-row-\(nextRow)", in: app).exists)
        button("menu-current-complete", in: app).click()
        XCTAssertTrue(element("menu-timer-readout", in: app).waitForNonExistence(timeout: 3))
        XCTAssertEqual(element("menu-today-heading", in: app).label, "Today · 6")
        XCTAssertFalse(element("menu-task-row-\(nextRow)", in: app).exists)
    }

    func testBreakActionsMatchTimerPage() {
        let app = launch(.rest)
        defer { app.terminate() }
        openPanel(app)
        let skip = button("Skip Break", in: app)
        XCTAssertTrue(skip.exists)
        skip.click()
        XCTAssertEqual(element("menu-timer-readout", in: app).label, "00:00")
        XCTAssertFalse(skip.exists)
        button("Start Next Focus", in: app).click()
        XCTAssertEqual(element("menu-timer-readout", in: app).label, "25:00")
        XCTAssertTrue(button("menu-timer-toggle", in: app).exists)
    }

    func testMenuBarEnglishLight() { captureStates(language: "en", dark: false) }
    func testMenuBarEnglishDark() { captureStates(language: "en", dark: true) }
    func testMenuBarChineseLight() { captureStates(language: "zh-Hans", dark: false) }
    func testMenuBarChineseDark() { captureStates(language: "zh-Hans", dark: true) }

    private func captureStates(language: String, dark: Bool) {
        for state in State.allCases {
            let app = launch(state, language: language, dark: dark)
            defer { app.terminate() }
            let status = revealStatusItem(in: app)
            let name = "\(language)-\(dark ? "dark" : "light")-\(state.rawValue)"
            attach(status.screenshot(), named: "\(name)-status")

            openPanel(app)
            let panel = panel(in: app)
            if let time = state.time {
                XCTAssertEqual(element("menu-timer-readout", in: panel).label, time)
                XCTAssertFalse(element("menu-task-row-\(first)", in: panel).exists)
            } else if state == .empty {
                let empty = language == "en" ? "No tasks due today" : "今天没有到期的任务"
                XCTAssertEqual(element("menu-no-tasks", in: panel).label, empty)
            } else {
                XCTAssertTrue(element("menu-next-title", in: panel).exists)
            }
            if state != .empty {
                XCTAssertEqual(element("menu-today-heading", in: panel).label, language == "en" ? "Today · 7" : "今天 · 7")
            }
            attach(panel.screenshot(), named: name)
        }
    }

    private func launch(_ state: State, language: String = "en", dark: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-menu-state=\(state.rawValue)", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN",
            "--mac-ui-test", "--mac-ui-test-reset", "-NSQuitAlwaysKeepsWindows", "NO",
        ]
        app.launch()
        XCTAssertTrue(app.mainTestWindow.waitForExistence(timeout: 10))
        return app
    }

    private func revealStatusItem(in app: XCUIApplication) -> XCUIElement {
        let display = CGDisplayBounds(CGMainDisplayID())
        let window = app.mainTestWindow
        let frame = window.frame
        window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: display.maxX - 180 - frame.minX, dy: display.minY - frame.minY))
            .hover()
        let status = app.statusItems.firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 5), app.debugDescription)
        return status
    }

    private func openPanel(_ app: XCUIApplication) {
        let footerButton = button("menu-open-next", in: app)
        if !footerButton.exists {
            let status = revealStatusItem(in: app)
            status.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        }
        XCTAssertTrue(footerButton.waitForExistence(timeout: 5), app.debugDescription)
    }

    private func panel(in app: XCUIApplication) -> XCUIElement {
        app.windows.containing(.button, identifier: "menu-open-next").firstMatch
    }

    private func element(_ id: String, in parent: XCUIElement) -> XCUIElement {
        parent.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func button(_ id: String, in parent: XCUIElement) -> XCUIElement {
        parent.buttons[id].firstMatch
    }

    private func attach(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
