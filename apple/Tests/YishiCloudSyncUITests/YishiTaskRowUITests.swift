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

        let running = try runningMacUITestApplication()
        let appURL = try XCTUnwrap(running.bundleURL)
        let bundle = try XCTUnwrap(Bundle(url: appURL))
        XCTAssertEqual(bundle.object(forInfoDictionaryKey: "NSAutoFillRequiresTextContentTypeForOneTimeCodeOnMac") as? Bool, true)
    }
    #elseif os(iOS)
    func testRecurringEffortTwoDefaultBlocks() {
        exerciseRecurringEffort(second: .automatic, useClassicDefault: true)
    }

    func testRecurringEffortShorterSecondBlock() {
        exerciseRecurringEffort(second: .shorter)
    }

    func testRecurringEffortShorterSecondBlockStoppedEarly() {
        exerciseRecurringEffort(second: .stopped)
    }

    func testRecurringEffortSecondBlockWhileBackgrounded() {
        exerciseRecurringEffort(second: .background)
    }

    func testRecurringEffortRecoversAfterBackgroundTermination() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--demo-no-animations", "--demo-no-live-activity", "-AppleLanguages", "(en)",
            "-taskReminderPermissionRequested", "YES"
        ]
        app.launch()
        setOneMinuteFocus(in: app)
        let id = String(addDailyEffortTask(in: app, turnOffReminder: true).identifier.dropFirst("task-details-".count))
        let timer = app.buttons["task-timer-\(id)"]
        let play = app.buttons["focus-control-play.fill"]
        let effort = app.buttons["Task effort"]
        let breakControl = app.buttons["focus-control-forward.end"]

        tap(timer)
        let dial = app.sliders["focus-dial"].firstMatch
        XCTAssertTrue((dial.value as? String)?.hasPrefix("1 min") == true, String(describing: dial.value))
        tap(play)
        XCTAssertTrue(breakControl.waitForExistence(timeout: 72))
        XCTAssertEqual(effort.value as? String, "1 completed")

        // A normal cold launch confirms the first record was saved.
        app.terminate()
        app.launch()
        show(timer, in: app)
        capture("Cold launch after first recorded block", app)
        tap(timer)
        XCTAssertEqual(effort.value as? String, "1 completed")
        tap(play)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(
            app.wait(for: .runningBackground, timeout: 5) || app.wait(for: .runningBackgroundSuspended, timeout: 5)
        )
        let suspended = app.wait(for: .runningBackgroundSuspended, timeout: 8)
        XCTContext.runActivity(named: "Confirmed suspended before simulated process loss: \(suspended)") { _ in }
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        let deadlinePassed = expectation(description: "The terminated process's focus deadline passes")
        DispatchQueue.main.asyncAfter(deadline: .now() + 62) { deadlinePassed.fulfill() }
        wait(for: [deadlinePassed], timeout: 68)
        app.launch()
        show(timer, in: app)
        capture("Cold launch after second block elapsed", app)
        tap(timer)
        XCTAssertEqual(effort.value as? String, "2 completed")
    }

    private enum SecondBlock {
        case automatic, shorter, stopped, background
    }

    private func exerciseRecurringEffort(second: SecondBlock, useClassicDefault: Bool = false) {
        var arguments = ["--demo-settings", "--demo-no-animations"]
        if !useClassicDefault { arguments.append("--demo-settings-short") }
        let app = launch(language: "en", dark: false, arguments: arguments)
        let row = createDailyEffortTask(in: app)
        let id = String(row.identifier.dropFirst("task-details-".count))
        let timer = app.buttons["task-timer-\(id)"]
        let play = app.buttons["focus-control-play.fill"]
        let collapse = app.buttons["collapse-timer"]
        let mini = app.buttons["mini-timer-open"].firstMatch
        let effort = app.buttons["Task effort"].firstMatch
        let dial = app.sliders["focus-dial"].firstMatch
        let breakOver = app.descendants(matching: .any)["focus-break-over"].firstMatch
        let timeout: TimeInterval = useClassicDefault ? 245 : 36
        tap(timer)
        let defaultMinutes = useClassicDefault ? 25 : 2
        XCTAssertTrue((dial.value as? String)?.hasPrefix("\(defaultMinutes) min") == true)
        XCTAssertEqual(effort.value as? String, "0 completed")
        tap(play)
        XCTAssertTrue(breakOver.waitForExistence(timeout: timeout))
        XCTAssertEqual(effort.value as? String, "1 completed")
        tap(collapse)
        show(row, in: app)
        capture("First block - Algorithm task row", app)

        if second == .shorter || second == .stopped {
            shortenNextBlock(timer, in: app)
        } else {
            tap(mini)
            XCTAssertTrue(breakOver.waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["focus-control-stop.fill"].exists)
        }

        tap(play)
        if second == .stopped {
            tap(app.buttons["focus-control-stop.fill"])
            show(row, in: app)
            capture("Stopped second block - Algorithm task row", app)
            tap(timer)
            XCTAssertEqual(effort.value as? String, "1 completed")
            return
        }
        tap(collapse)
        if second == .background {
            XCUIDevice.shared.press(.home)
            XCTAssertTrue(
                app.wait(for: .runningBackground, timeout: 5) || app.wait(for: .runningBackgroundSuspended, timeout: 5)
            )
            let elapsed = expectation(description: "Accelerated focus and break deadlines pass offscreen")
            DispatchQueue.main.asyncAfter(deadline: .now() + 32) { elapsed.fulfill() }
            wait(for: [elapsed], timeout: 36)
            let stateAtBreakEnd = app.state
            XCTAssertTrue([.runningBackground, .runningBackgroundSuspended].contains(stateAtBreakEnd))
            XCTContext.runActivity(named: "Suspended at break end: \(stateAtBreakEnd == .runningBackgroundSuspended)") { _ in }
            app.activate()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        }

        let showsBreakOver = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND value == %@", "Break over"), object: mini
        )
        XCTAssertEqual(XCTWaiter.wait(for: [showsBreakOver], timeout: timeout), .completed, app.debugDescription)
        show(row, in: app)
        capture(
            second == .background ? "Foreground before reopening the timer" : "Second block - Algorithm task row",
            app
        )
        tap(mini)
        XCTAssertEqual(effort.value as? String, "2 completed")

        if second == .automatic {
            verifySuccessorStartsWithoutCompletedBlocks(after: id, in: app)
        }
    }

    private func shortenNextBlock(_ timer: XCUIElement, in app: XCUIApplication) {
        // Opening and dismissing another draft clears the break and exposes the dial again.
        let otherTimer = app.buttons["task-timer-33333333-3333-3333-3333-333333333333"]
        show(otherTimer, in: app)
        tap(otherTimer)
        tap(app.buttons["collapse-timer"])
        app.swipeDown()
        show(timer, in: app)
        tap(timer)
        let dial = app.sliders["focus-dial"].firstMatch
        XCTAssertTrue(dial.waitForExistence(timeout: 5))
        let start = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.09))
        let end = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.83, dy: 0.24))
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertTrue((dial.value as? String)?.hasPrefix("1 min") == true, String(describing: dial.value))
    }

    private func verifySuccessorStartsWithoutCompletedBlocks(after id: String, in app: XCUIApplication) {
        tap(app.buttons["collapse-timer"])
        let complete = app.buttons["task-complete-\(id)"]
        show(complete, in: app)
        tap(complete)
        XCTAssertTrue(complete.waitForNonExistence(timeout: 5))
        let successor = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier != %@ AND label CONTAINS %@",
            "task-details-", "task-details-\(id)", "Algorithm"
        )).firstMatch
        let later = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Later · ")).firstMatch
        if !successor.exists {
            show(later, in: app)
            later.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        }
        show(successor, in: app)
        let successorID = String(successor.identifier.dropFirst("task-details-".count))
        tap(app.buttons["task-timer-\(successorID)"])
        XCTAssertEqual(app.buttons["Task effort"].firstMatch.value as? String, "0 completed")
    }

    private func createDailyEffortTask(in app: XCUIApplication) -> XCUIElement {
        for id in [report, "22222222-2222-2222-2222-222222222222"] {
            let complete = app.buttons["task-complete-\(id)"]
            show(complete, in: app)
            tap(complete)
        }
        return addDailyEffortTask(in: app)
    }

    private func addDailyEffortTask(in app: XCUIApplication, turnOffReminder: Bool = false) -> XCUIElement {
        tap(app.buttons["task-new"].firstMatch)
        let repeatPicker = app.descendants(matching: .any)["task-repeat-picker"].firstMatch
        show(repeatPicker, in: app)
        tap(repeatPicker)
        tap(app.buttons["Daily"].firstMatch)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        tap(title)
        title.typeText("Algorithm")
        if turnOffReminder {
            let reminder = app.descendants(matching: .any)["task-reminder-picker"].firstMatch
            show(reminder, in: app)
            tap(reminder)
            tap(app.buttons["None"].firstMatch)
        }
        tap(app.buttons["task-detail-save"].firstMatch)
        let row = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "task-details-", "Algorithm"
        )).firstMatch
        show(row, in: app)
        XCTAssertTrue(row.label.contains("Next #1"), row.label)
        return row
    }

    private func setOneMinuteFocus(in app: XCUIApplication) {
        tap(app.tabBars.buttons["Settings"].firstMatch)
        tap(app.descendants(matching: .any)["focus-settings-link"].firstMatch)
        let decrement = app.steppers["focus-length"].buttons["focus-length-Decrement"]
        XCTAssertTrue(decrement.waitForExistence(timeout: 5))
        for _ in 0..<24 where decrement.isEnabled {
            decrement.tap()
        }
        tap(app.tabBars.buttons["Tasks"].firstMatch)
    }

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
        try assertRunningTimerAccent(button)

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
        let selectedTab = bar.buttons.matching(NSPredicate(format: "label IN %@", ["Tasks", "任务"])).firstMatch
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
        XCTAssertEqual(app.tabBars.firstMatch.buttons.count, 4)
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
        let effort = app.buttons["Task effort"].firstMatch
        XCTAssertTrue(effort.waitForExistence(timeout: 5))
        let screen = app.frame
        let effortFrame = effort.frame
        // Start beside the effort button so the system dismissal gesture receives the touch.
        let lowerStart = (effortFrame.midY - screen.minY) / screen.height
        let besideEffort = (effortFrame.minX - screen.minX - 24) / screen.width
        dragTimer(in: app, from: lowerStart, to: 0.96, horizontalPosition: besideEffort, velocity: .fast)
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5))
        XCTAssertTrue(mini.waitForExistence(timeout: 5))

        show(rowTimer, in: app)
        tap(rowTimer)
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        collapseTimer(collapse, in: app)
        XCTAssertTrue(mini.isHittable)
    }

    func dragTimer(
        in app: XCUIApplication, from startY: Double, to endY: Double,
        horizontalPosition: Double = 0.52, velocity: XCUIGestureVelocity = .slow
    ) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: horizontalPosition, dy: startY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: horizontalPosition, dy: endY))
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
