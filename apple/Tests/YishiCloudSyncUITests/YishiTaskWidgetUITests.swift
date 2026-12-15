import XCTest

final class YishiTaskWidgetUITests: XCTestCase {
    @MainActor
    func testWidgetStartsAndCompletesInTheAppStore() throws {
        continueAfterFailure = false
        let app = widgetApp(language: "en")
        app.launch()
        let start = app.buttons["widget-task-start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        let history = app.staticTexts["widget-focus-history"]
        let oldHistory = history.label
        activate(start)

        let timedTask = app.staticTexts["widget-timed-task"]
        let running = NSPredicate(format: "label != 'Ready'")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: running, evaluatedWith: timedTask)], timeout: 8), .completed)
        let title = timedTask.label
        XCTAssertEqual(app.staticTexts["widget-timed-seconds"].label, "1500")
        XCTAssertFalse(start.exists)
        #if os(iOS)
        XCTAssertTrue(app.images["widget-live-activity"].waitForExistence(timeout: 10))
        #endif
        capture("Widget task focusing", app: app)

        let complete = app.buttons["widget-task-complete"].firstMatch
        XCTAssertTrue(complete.exists)
        activate(complete)
        let completed = app.staticTexts["widget-completed-tasks"]
        let updated = NSPredicate(format: "label CONTAINS %@", title)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: updated, evaluatedWith: completed)], timeout: 8), .completed)
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(timedTask.label, "Ready")
        XCTAssertNotEqual(history.label, oldHistory)

        app.terminate()
        app.launch()
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: updated, evaluatedWith: completed)], timeout: 8), .completed)
        XCTAssertTrue(history.label.contains(title))
        capture("Widget completion persisted after relaunch", app: app)
    }

    #if os(macOS)
    @MainActor
    func testRenderWidgetMatrix() throws {
        let directory = URL(filePath: "/tmp/yishi-evidence/widgets-renders", directoryHint: .isDirectory)
            .appending(component: UUID().uuidString, directoryHint: .isDirectory)
        for language in ["en", "zh-Hans"] {
            let app = widgetApp(language: language)
            let renders = directory.appending(component: language, directoryHint: .isDirectory)
            app.launchEnvironment["YISHI_WIDGET_RENDER_DIRECTORY"] = renders.path
            app.launchEnvironment["YISHI_WIDGET_RENDER_LANGUAGE"] = language
            app.launch()
            let result = app.staticTexts["widget-render-result"]
            let written = NSPredicate(format: "label == '72'")
            XCTAssertEqual(
                XCTWaiter.wait(for: [expectation(for: written, evaluatedWith: result)], timeout: 25), .completed, result.label
            )
            let files = try FileManager.default.contentsOfDirectory(at: renders, includingPropertiesForKeys: nil)
            XCTAssertEqual(files.count, 72)
            XCTAssertTrue(try files.allSatisfy { try Data(contentsOf: $0).count > 500 })
            app.terminate()
        }
        let evidence = XCTAttachment(string: directory.path)
        evidence.name = "Widget screenshots directory"
        evidence.lifetime = .keepAlways
        add(evidence)
    }
    #endif

    @MainActor
    private func widgetApp(language: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--seed-demo", "--demo-no-animations", "-AppleLanguages", "(\(language))"]
        #if os(macOS)
        app.launchArguments += ["--mac-ui-test", "--mac-ui-test-reset"]
        #endif
        app.launchEnvironment["YISHI_WIDGET_TEST_ID"] = UUID().uuidString
        return app
    }

    @MainActor
    private func activate(_ button: XCUIElement) {
        #if os(macOS)
        button.click()
        #else
        button.tap()
        #endif
    }

    @MainActor
    private func capture(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
