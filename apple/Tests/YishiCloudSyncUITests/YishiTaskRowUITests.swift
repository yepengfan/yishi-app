#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif
import Vision
import XCTest

extension YishiTaskFirstUITests {
    func testSecondaryPlayEnglishLight() throws { try checkSecondaryPlay(language: "en", dark: false) }
    func testSecondaryPlayChineseDark() throws { try checkSecondaryPlay(language: "zh-Hans", dark: true) }

    private func checkSecondaryPlay(language: String, dark: Bool) throws {
        let app = launch(language: language, dark: dark, arguments: ["--demo-scroll-candidates"])
        let suggestionPrefix = language == "en" ? "Start focusing on " : "开始专注队列 "
        let suggestions = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", suggestionPrefix))
        show(suggestions.firstMatch, in: app)
        capture("Tasks \(language) \(dark ? "dark" : "light") secondary play", app)

        let taskButtons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "task-timer-"))
        let standardButton = taskButtons.allElementsBoundByIndex.last {
            #if os(macOS)
            $0.identifier != "task-timer-\(report)" && $0.isHittable(in: app.taskPlanningList)
            #else
            $0.identifier != "task-timer-\(report)" && $0.isHittable
            #endif
        }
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
    /// `FocusSettingsTests.recurringTaskEffortAcrossMidnight` covers full, shorter and stopped second blocks. This is the
    /// block that ends while the app is in the background.
    func testRecurringEffortSecondBlockWhileBackgrounded() {
        let app = launch(language: "en", dark: false, arguments: [
            "--demo-settings", "--demo-no-animations", "--demo-settings-short",
        ])
        let row = createDailyEffortTask(in: app)
        let id = String(row.identifier.dropFirst("task-details-".count))
        let play = app.buttons["focus-control-play.fill"]
        let collapse = app.buttons["collapse-timer"]
        let mini = app.buttons["mini-timer-open"].firstMatch
        let effort = app.buttons["Task effort"].firstMatch
        let breakOver = app.descendants(matching: .any)["focus-break-over"].firstMatch
        tap(app.buttons["task-timer-\(id)"])
        XCTAssertTrue((app.sliders["focus-dial"].firstMatch.value as? String)?.hasPrefix("2 min") == true)
        XCTAssertEqual(effort.value as? String, "0 completed")
        tap(play)
        XCTAssertTrue(breakOver.waitForExistence(timeout: 36))
        XCTAssertEqual(effort.value as? String, "1 completed")
        tap(collapse)
        show(row, in: app)
        capture("First block - Algorithm task row", app)

        tap(mini)
        XCTAssertTrue(breakOver.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["focus-control-stop.fill"].exists)
        tap(play)
        tap(collapse)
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

        let showsBreakOver = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND value == %@", "Break over. Remaining time: 0 seconds"),
            object: mini
        )
        XCTAssertEqual(XCTWaiter.wait(for: [showsBreakOver], timeout: 36), .completed, app.debugDescription)
        show(row, in: app)
        capture("Foreground before reopening the timer", app)
        tap(mini)
        XCTAssertEqual(effort.value as? String, "2 completed")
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
        let mini = app.buttons["mini-timer-open"].firstMatch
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
        XCTAssertTrue(mini.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(timer.exists)
        capture("Cold launch after first recorded block", app)
        tap(mini)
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
        XCTAssertTrue(mini.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(timer.exists)
        capture("Cold launch after second block elapsed", app)
        tap(mini)
        XCTAssertEqual(effort.value as? String, "2 completed")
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
        app.openFullNewTaskForm()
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
        XCTAssertEqual(app.firstPlanningRow.identifier, row.identifier)
        return row
    }

    private func setOneMinuteFocus(in app: XCUIApplication) {
        tap(app.tabBars.buttons["Settings"].firstMatch)
        let decrement = app.steppers["focus-length"].buttons["focus-length-Decrement"]
        XCTAssertTrue(decrement.waitForExistence(timeout: 5))
        for _ in 0..<24 where decrement.isEnabled {
            decrement.tap()
        }
        tap(app.tabBars.buttons["Tasks"].firstMatch)
    }

    func testRecurringSubtitleFitsLargestTextSize() throws {
        let app = try assertRecurringSubtitleFits(
            size: "UICTContentSizeCategoryAccessibilityXXXL", screenshotName: "Recurring accessible subtitle"
        )
        let completion = app.buttons["task-complete-\(report)"]
        let details = app.buttons["task-details-\(report)"]
        XCTAssertLessThanOrEqual(completion.frame.maxX, details.frame.minX, "The completion circle should clear the title.")
    }

    func testRecurringSubtitleFitsLargestStandardTextSize() throws {
        try assertRecurringSubtitleFits(
            size: "UICTContentSizeCategoryXXXL", screenshotName: "Recurring large-text subtitle"
        )
    }

    @discardableResult
    private func assertRecurringSubtitleFits(size: String, screenshotName: String) throws -> XCUIApplication {
        continueAfterFailure = false
        let app = launch(language: "en", dark: false, arguments: [
            "--demo-recurring",
            "-UIPreferredContentSizeCategoryName", size,
        ])
        respondToPermissionPrompt()
        let recurring = app.buttons["task-details-\(report)"]
        show(recurring, in: app)
        let list = app.taskPlanningList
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
        XCTAssertNotNil(
            visible.range(of: #"Today \d+:\d+ ?[ap]m"#, options: .regularExpression),
            "The due time should fit in the recurring row. Visible text: \(visible)"
        )
        XCTAssertFalse(visible.contains("2h 45m"), "A started task shows its dots in place of the estimate.")
        XCTAssertTrue((recurring.value as? String)?.contains("completed") == true, recurring.debugDescription)
        return app
    }
    #endif
}

extension YishiTaskFirstUITests {
    #if os(iOS)
    func assertMiniTimerHasNoTaskTitle(_ mini: XCUIElement, title: String) {
        guard let image = mini.screenshot().image.cgImage else {
            XCTFail("Unable to read the mini timer screenshot")
            return
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        XCTAssertNoThrow(try VNImageRequestHandler(cgImage: image).perform([request]))
        let characters = request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ") ?? ""
        let titleWords = title.split(separator: " ").filter { $0.count > 4 }
        XCTAssertFalse(titleWords.contains { characters.localizedCaseInsensitiveContains(String($0)) }, characters)
    }

    func minimizeTabBar(in app: XCUIApplication, mini: XCUIElement) {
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
    }

    func assertTabBarMinimizes(in app: XCUIApplication, mini: XCUIElement, collapse: XCUIElement) {
        minimizeTabBar(in: app, mini: mini)
        capture("24 Running Tasks with minimized timer bar", app)
        tap(mini)
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].waitForExistence(timeout: 5))
        collapseTimer(collapse, in: app)
        scrollTasks(in: app, towardEnd: false)
        capture("25 Tab bar after the return scroll", app)
        let bar = app.tabBars.firstMatch
        let selectedTab = bar.buttons.matching(NSPredicate(format: "label IN %@", ["Tasks", "任务"])).firstMatch
        tap(selectedTab)
        let queue = bar.buttons.matching(NSPredicate(format: "label IN %@", ["Queue", "队列"])).firstMatch
        let settings = bar.buttons.matching(NSPredicate(format: "label IN %@", ["Settings", "设置"])).firstMatch
        let expanded = NSPredicate { _, _ in
            selectedTab.frame.midY - mini.frame.midY > 28 && queue.isHittable && settings.isHittable
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: expanded, object: nil)], timeout: 5),
                       .completed)
    }

    func scrollTasks(in app: XCUIApplication, towardEnd: Bool) {
        let list = app.taskPlanningList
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

        XCTAssertFalse(rowTimer.exists)
        tap(mini)
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        collapseTimer(collapse, in: app)
        XCTAssertTrue(mini.isHittable)
    }

    /// A sheet of full height needs a pull of half a screen, so a slow swipe from its middle did not close it.
    func testEffortSheetClosesWithAShortSwipeFromItsMiddle() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-morning"])
        tap(app.buttons["task-timer-\(report)"].firstMatch)
        tap(app.buttons["Task effort"].firstMatch)
        let sessions = app.staticTexts["Sessions"].firstMatch
        XCTAssertTrue(sessions.waitForExistence(timeout: 5))
        let middle = sessions.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(
            forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 100)),
            withVelocity: .slow, thenHoldForDuration: 0
        )
        XCTAssertTrue(sessions.waitForNonExistence(timeout: 3), app.debugDescription)
    }

    /// The first tick of the countdown must not take the page away from the finger.
    func testTimerCollapseRightAfterStart() {
        // The first start on a new device asks about notifications, over the page.
        openAndStartTimer(in: launch(language: "en", dark: false))
        respondToPermissionPrompt()

        // Only the first start after a launch showed the fault, so launch again.
        let app = launch(language: "en", dark: false)
        let mini = app.buttons["mini-timer-open"].firstMatch
        let collapse = app.buttons["collapse-timer"]
        let start = openAndStartTimer(in: app)
        // The finger goes down 0.75 s after Start and is still moving when 25:00 turns to 24:59.
        Thread.sleep(forTimeInterval: max(0, 0.8 - Date.now.timeIntervalSince(start)))
        dragTimer(in: app, from: 0.48, to: 0.93, velocity: .default)
        XCTAssertTrue(collapse.waitForNonExistence(timeout: 5))
        XCTAssertTrue(mini.waitForExistence(timeout: 5))
        assertCountsDown(mini)

        tap(mini)
        let time = app.descendants(matching: .any)["focus-time"].firstMatch
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        dragTimer(in: app, from: 0.48, to: 0.52)
        XCTAssertTrue(collapse.isHittable)
        assertCountsDown(time)
    }

    /// Returns the moment just before the tap on Start.
    @discardableResult
    private func openAndStartTimer(in app: XCUIApplication) -> Date {
        let rowTimer = app.buttons["task-timer-\(report)"]
        let play = app.buttons["focus-control-play.fill"]
        show(rowTimer, in: app)
        tap(rowTimer)
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        let start = Date.now
        tap(play)
        return start
    }

    private func assertCountsDown(_ element: XCUIElement) {
        let before = element.value as? String
        XCTAssertNotNil(before)
        XCTAssertTrue(becomesTrue(within: 5) { element.value as? String != before }, before ?? "")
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

extension YishiTaskFirstUITests {
    func testRunningLaterTaskKeepsItsRow() {
        let app = launch(language: "en", dark: false, arguments: ["--demo-morning"])
        let laterTimer = app.buttons["task-timer-\(nextTask)"]
        show(laterTimer, in: app)
        tap(laterTimer)
        tap(app.buttons["focus-control-play.fill"])
        collapseTimer(app.buttons["collapse-timer"], in: app)

        let later = app.buttons["task-details-\(nextTask)"]
        show(later, in: app)
        let first = app.buttons["task-details-\(report)"]
        XCTAssertTrue(later.label.contains("In progress"), later.debugDescription)
        XCTAssertLessThan(first.frame.midY, later.frame.midY)
        #if os(macOS)
        XCTAssertNotNil(laterTimer.value as? String)
        #else
        XCTAssertFalse(laterTimer.exists)
        #endif
        app.assertNoCompactPauseButton()
        capture("Running task keeps its later row", app)
    }
}
