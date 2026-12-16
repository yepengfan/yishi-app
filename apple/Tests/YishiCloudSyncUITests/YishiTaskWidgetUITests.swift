import XCTest

final class YishiTaskWidgetUITests: XCTestCase {
    @MainActor
    func testWidgetChecklistRequiresAnotherTapAfterTheLastStep() {
        continueAfterFailure = false
        let app = widgetApp(language: "en")
        app.launchEnvironment["YISHI_WIDGET_TEST_CHECKLIST"] = "1"
        app.launch()

        let check = app.buttons.matching(identifier: "widget-task-complete")
            .matching(NSPredicate(format: "label == %@", "Check Review the draft")).firstMatch
        XCTAssertTrue(check.waitForExistence(timeout: 8))
        activate(check)

        let complete = app.buttons.matching(identifier: "widget-task-complete")
            .matching(NSPredicate(format: "label == %@", "Complete Widget checklist")).firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 8))
        capture("Widget checklist after the last step", app: app)
        activate(complete)

        let completed = matchingText("widget-completed-tasks", in: app, equalTo: "Widget checklist")
        XCTAssertTrue(completed.waitForExistence(timeout: 8))
        app.terminate()
        app.launch()
        XCTAssertTrue(completed.waitForExistence(timeout: 8))
    }

    @MainActor
    func testWidgetStartsAndCompletesInTheAppStore() throws {
        continueAfterFailure = false
        let app = widgetApp(language: "en")
        app.launch()
        let start = app.buttons["widget-task-start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        let history = app.staticTexts["widget-focus-history"]
        let oldHistory = textValue(history)
        activate(start)

        let timedTask = app.staticTexts["widget-timed-task"]
        let scheduled = matchingText("widget-timed-seconds", in: app, equalTo: "1500")
        XCTAssertTrue(scheduled.waitForExistence(timeout: 8))
        let title = textValue(timedTask)
        XCTAssertFalse(title.isEmpty)
        XCTAssertNotEqual(title, "Ready")
        XCTAssertFalse(start.exists)
        #if os(iOS)
        XCTAssertTrue(app.images["widget-live-activity"].waitForExistence(timeout: 10))
        #endif
        capture("Widget task focusing", app: app)

        let complete = app.buttons["widget-task-complete"].firstMatch
        XCTAssertTrue(complete.exists)
        activate(complete)
        let completed = app.staticTexts.matching(identifier: "widget-completed-tasks")
            .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", title, title)).firstMatch
        XCTAssertTrue(completed.waitForExistence(timeout: 8))
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(textValue(timedTask), "Ready")
        XCTAssertNotEqual(textValue(history), oldHistory)

        app.terminate()
        app.launch()
        XCTAssertTrue(completed.waitForExistence(timeout: 8))
        XCTAssertTrue(textValue(history).contains(title))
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
            let written = matchingText("widget-render-result", in: app, equalTo: "72")
            XCTAssertTrue(written.waitForExistence(timeout: 25), textValue(app.staticTexts["widget-render-result"]))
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
    private func textValue(_ element: XCUIElement) -> String {
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }

    @MainActor
    private func matchingText(_ id: String, in app: XCUIApplication, equalTo value: String) -> XCUIElement {
        app.staticTexts.matching(identifier: id)
            .matching(NSPredicate(format: "label == %@ OR value == %@", value, value)).firstMatch
    }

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
