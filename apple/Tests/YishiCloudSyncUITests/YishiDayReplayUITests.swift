import XCTest

/// The replay of an ended day, on a fixed sample day. Yesterday has focus, overtime, meetings and sleep.
@MainActor
final class YishiDayReplayUITests: XCTestCase {
    func testEnglishLight() { exerciseReplay(language: "en", dark: false) }
    func testChineseDark() { exerciseReplay(language: "zh-Hans", dark: true) }

    private func exerciseReplay(language: String, dark: Bool) {
        continueAfterFailure = false
        let chinese = language != "en"
        let app = launch(["--demo-tab=schedule", dark ? "--demo-dark" : "--demo-light"], language: language)
        openSchedule(in: app)
        let entry = element("schedule-replay", in: app)
        XCTAssertTrue(element("schedule-date", in: app).waitForExistence(timeout: 8))
        XCTAssertFalse(entry.exists, "Today cannot be replayed.")
        #if os(macOS)
        assertReplayCommand(isEnabled: false, chinese: chinese, in: app)
        #else
        assertScheduleBar(in: app, hasReplay: false, name: "today")
        #endif
        let today = scheduleDate(in: app)
        moveDay(in: app, forward: true)
        _ = waitForScheduleDate(in: app, toLeave: today)
        XCTAssertFalse(entry.exists, "The future cannot be replayed.")
        #if os(iOS)
        assertScheduleBar(in: app, hasReplay: false, name: "future")
        #endif
        moveDay(in: app, forward: false)
        moveDay(in: app, forward: false)
        assertEndedDay(entry, chinese: chinese, in: app)

        activate(entry)
        let play = element("replay-play", in: app), timeline = element("replay-timeline", in: app)
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        XCTAssertTrue(entry.waitForNonExistence(timeout: 4))
        XCTAssertEqual(play.label, chinese ? "播放" : "Play")
        XCTAssertEqual(element("replay-back", in: app).label, chinese ? "后退一小时" : "Back One Hour")
        XCTAssertEqual(element("replay-forward", in: app).label, chinese ? "前进一小时" : "Forward One Hour")
        XCTAssertTrue(sceneText(in: app).contains(chinese ? "在床上睡觉" : "asleep in bed"), sceneText(in: app))
        settle(2)
        capture("02 Midnight", app)
        #if os(iOS)
        assertRoom(in: app, minimumHeight: 120)
        assertControlsClearTheMiniTimer(in: app)
        #endif
        visitTheDay(in: app, chinese: chinese)

        // 16:05 to 16:20 is overtime.
        scrub(timeline, toHour: 16.2)
        XCTAssertTrue(wait(forScene: chinese ? "超过计划时间" : "after the planned time", in: app), sceneText(in: app))
        settle(1)
        attachPage("19 Overtime", app, allowing: .lightAreas)

        // Dragging the timeline moves the clock, and playing from near the end stops on the summary.
        scrub(timeline, toHour: 22.3)
        XCTAssertTrue(wait(forScene: chinese ? "22:" : "10:", in: app), sceneText(in: app))
        activate(play)
        XCTAssertTrue(wait(for: play, label: chinese ? "重新播放" : "Play Again", timeout: 6))
        // The summary follows the button a moment later.
        XCTAssertTrue(wait(forScene: chinese ? "10 次专注" : "10 focus sessions", in: app), sceneText(in: app))
        settle(1)
        capture("20 Summary", app)

        activate(play)
        XCTAssertTrue(wait(for: play, label: chinese ? "暂停" : "Pause", timeout: 3))
        activate(play)
        XCTAssertTrue(wait(for: play, label: chinese ? "播放" : "Play", timeout: 3))
        #if os(macOS)
        exerciseKeyboard(in: app, play: play, chinese: chinese)
        settle(1) // In one run an Escape a fifth of a second after Space did nothing.
        app.typeKey(.escape, modifierFlags: [])
        #else
        app.navigationBars.buttons.element(boundBy: 0).tap()
        #endif
        XCTAssertTrue(play.waitForNonExistence(timeout: 4))
        XCTAssertTrue(entry.waitForExistence(timeout: 4), "Schedule is still on the ended day.")
        capture("21 Back on Schedule", app)
        let ended = scheduleDate(in: app)
        chooseScheduleAgain(in: app)
        XCTAssertEqual(waitForScheduleDate(in: app, toLeave: ended), today)
        XCTAssertTrue(entry.waitForNonExistence(timeout: 4))
    }

    private func assertEndedDay(_ entry: XCUIElement, chinese: Bool, in app: XCUIApplication) {
        XCTAssertTrue(entry.waitForExistence(timeout: 4))
        XCTAssertEqual(entry.label, chinese ? "回放这一天" : "Replay Day")
        XCTAssertLessThan(entry.frame.midX, element("schedule-breakdown-open", in: app).frame.midX)
        #if os(iOS)
        assertScheduleBar(in: app, hasReplay: true, name: "past")
        // The calendar loads after the page appears.
        XCTAssertTrue(app.buttons["schedule-event-weekly"].firstMatch.waitForExistence(timeout: 4))
        #else
        assertReplayCommand(isEnabled: true, chinese: chinese, in: app)
        settle(1) // The menu fades out.
        #endif
        capture("01 Ended day", app)
    }

    #if os(iOS)
    /// Replay sits alone on the left, Time by Task on the right, and the title stays centered. Schedule has no Today
    /// button, so nothing else shares the bar.
    private func assertScheduleBar(in app: XCUIApplication, hasReplay: Bool, name: String) {
        let bar = app.navigationBars.firstMatch.frame, title = element("schedule-date", in: app)
        let replay = element("schedule-replay", in: app)
        let breakdown = element("schedule-breakdown-open", in: app)
        XCTAssertTrue(wait { replay.exists == hasReplay })
        XCTAssertFalse(element("schedule-today", in: app).exists, "Schedule has no Today button.")
        // The day change crossfades; the picture waits for it.
        settle(0.6)
        capture("00 Bar \(name)", app)
        if UIDevice.current.userInterfaceIdiom == .phone, bar.width >= 400 {
            XCTAssertTrue(wait { abs(title.frame.midX - bar.midX) <= 2 }, "\(title.frame) in \(bar)")
        } else {
            // iPad keeps the tabs in the middle. The title must still show in full.
            XCTAssertGreaterThanOrEqual(title.frame.minX, bar.minX, "\(title.frame) in \(bar)")
            XCTAssertLessThanOrEqual(title.frame.maxX, breakdown.frame.minX, "\(title.frame)")
        }
        XCTAssertGreaterThan(breakdown.frame.maxX, bar.maxX - 48)
        if hasReplay {
            XCTAssertLessThan(replay.frame.minX, bar.minX + 48)
            XCTAssertLessThan(replay.frame.maxX, title.frame.minX)
        }
    }
    #endif

    /// Steps through the hours that show each kind of record, with one picture of each.
    private func visitTheDay(in app: XCUIApplication, chinese: Bool) {
        let forward = element("replay-forward", in: app)
        let scenes = [
            7: chinese ? "在休息" : "resting", 9: chinese ? "在书桌前专注" : "focusing at the desk",
            10: chinese ? "在书桌前开会" : "in a meeting at the desk", 13: chinese ? "在休息" : "resting",
            18: chinese ? "在休息" : "resting",
            20: chinese ? "在书桌前专注" : "focusing at the desk", 23: chinese ? "在床上睡觉" : "asleep in bed"
        ]
        for hour in 1...23 {
            if chinese {
                guard scenes[hour] != nil else { continue }
                scrub(element("replay-timeline", in: app), toHour: Double(hour) + 0.1)
            } else {
                activate(forward)
            }
            guard let expected = scenes[hour] else { continue }
            XCTAssertTrue(wait(forScene: expected, in: app), "\(hour): \(sceneText(in: app))")
            settle(0.6)
            attachPage(String(format: "%02d o'clock", hour), app, allowing: .lightAreas)
        }
    }

    /// Choosing Schedule again on the replay page closes the replay, like a Schedule link, and shows today around now.
    func testChoosingScheduleAgainClosesTheReplay() {
        continueAfterFailure = false
        let app = launch(["--demo-tab=schedule", "--demo-light"], language: "en")
        openSchedule(in: app)
        XCTAssertTrue(element("schedule-date", in: app).waitForExistence(timeout: 8))
        let today = scheduleDate(in: app)
        openReplay(in: app)
        let play = element("replay-play", in: app)
        activate(play)
        XCTAssertTrue(wait(for: play, label: "Pause", timeout: 3))
        capture("70 Playing before choosing Schedule again", app)

        chooseScheduleAgain(in: app)
        XCTAssertTrue(play.waitForNonExistence(timeout: 4), "The replay should close.")
        XCTAssertFalse(element("replay-room", in: app).exists, "The room should leave with the page.")
        XCTAssertEqual(scheduleDate(in: app), today)
        let now = app.descendants(matching: .any)["schedule-now-line"].firstMatch
        let scroll = app.scrollViews["schedule-scroll"].firstMatch
        XCTAssertTrue(wait { now.exists && scroll.frame.contains(CGPoint(x: now.frame.midX, y: now.frame.midY)) },
                      "Today should show the hours around now.")
        XCTAssertTrue(scheduleChoiceIsSelected(in: app))
        settle(0.6)
        capture("71 Today after choosing Schedule again", app)
    }

    func testSleepTimesApplyToTheReplay() {
        continueAfterFailure = false
        let app = launch(["--demo-tab=schedule", "--demo-light"], language: "en")
        openReplay(in: app)
        XCTAssertTrue(sceneText(in: app).contains("asleep in bed"), sceneText(in: app))
        #if os(macOS)
        activate(element("sidebar-settings", in: app))
        #else
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["Settings"].tap()
        #endif
        let bedtime = element("sleep-bedtime", in: app)
        XCTAssertTrue(bedtime.waitForExistence(timeout: 5))
        capture("30 Sleep settings", app)
        #if os(macOS)
        // 11:00 PM to 7:00 AM, the default wake time: with equal times there is no sleep.
        bedtime.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).click()
        app.typeText("7\t00\ta")
        #else
        bedtime.tap()
        let wheels = app.pickerWheels
        XCTAssertTrue(wheels.firstMatch.waitForExistence(timeout: 4))
        wheels.element(boundBy: 0).adjust(toPickerWheelValue: "7")
        if wheels.count > 2 { wheels.element(boundBy: 2).adjust(toPickerWheelValue: "am") }
        #endif
        capture("31 Equal sleep times", app)
        #if os(iOS)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        #endif
        openReplay(in: app)
        XCTAssertTrue(sceneText(in: app).contains("resting"), sceneText(in: app))
    }

    /// The timeline and summary keep working without the 3D room, and without calendar access.
    func testRoomFailureAndDeniedCalendar() {
        continueAfterFailure = false
        let app = launch(
            ["--demo-tab=schedule", "--demo-light", "--demo-replay-room-fails", "--demo-calendar-denied"], language: "en"
        )
        openReplay(in: app)
        let play = element("replay-play", in: app), timeline = element("replay-timeline", in: app)
        XCTAssertTrue(wait(timeout: 8) { self.sceneText(in: app).hasPrefix("Room Unavailable") }, sceneText(in: app))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        // The fallback keeps the page's layout: the stage stays inside the window, under the bar.
        let room = element("replay-room", in: app).frame, window = app.windows.firstMatch.frame
        play.assertHittable()
        timeline.assertHittable()
        XCTAssertLessThan(room.maxY, timeline.frame.minY)
        XCTAssertGreaterThanOrEqual(room.minY, window.minY)
        scrub(timeline, toHour: 9.9)
        XCTAssertTrue(wait(forScene: "9:", in: app), sceneText(in: app))
        XCTAssertTrue(sceneText(in: app).contains("resting"), "A denied calendar has no meetings. \(sceneText(in: app))")
        capture("40 Room unavailable", app)
        scrub(timeline, toHour: 23.3)
        activate(play)
        XCTAssertTrue(wait(for: play, label: "Play Again", timeout: 5))
        XCTAssertTrue(wait(forScene: "10 focus sessions", in: app), sceneText(in: app))
        XCTAssertFalse(sceneText(in: app).contains("Meetings"))
    }

    /// Going back an hour while playing moves the end of the day. Playback still stops on the summary, and Play
    /// Again plays the whole day and stops there once more.
    func testGoingBackWhilePlayingStillStopsOnTheSummary() {
        continueAfterFailure = false
        let app = launch(["--demo-tab=schedule", "--demo-light"], language: "en")
        openReplay(in: app)
        let play = element("replay-play", in: app), back = element("replay-back", in: app)
        scrub(element("replay-timeline", in: app), toHour: 18.2)
        XCTAssertTrue(wait(forScene: "6:", in: app), sceneText(in: app))
        // From about 18:10 the day ends 6 seconds after Play. The hour back moves the end one second later.
        activate(play)
        XCTAssertTrue(wait(for: play, label: "Pause", timeout: 3))
        activate(back)
        XCTAssertEqual(play.label, "Pause", "The hour back has to land while the day is still playing.")
        XCTAssertTrue(wait(for: play, label: "Play Again", timeout: 12), play.label)
        XCTAssertTrue(wait(forScene: "10 focus sessions", in: app), sceneText(in: app))
        assertStoppedOnTheSummary(play: play, back: back, in: app)

        activate(element("replay-forward", in: app))
        XCTAssertTrue(wait(for: play, label: "Play Again", timeout: 3), play.label)
        activate(play)
        XCTAssertTrue(wait(for: play, label: "Pause", timeout: 3))
        XCTAssertTrue(wait(for: play, label: "Play Again", timeout: 30), play.label)
        assertStoppedOnTheSummary(play: play, back: back, in: app)
    }

    /// The Play Again label alone cannot tell a stopped transport from one still running past the end. An hour back
    /// can: it leaves a stopped day paused at 23:00, but a running one plays on to the summary.
    private func assertStoppedOnTheSummary(play: XCUIElement, back: XCUIElement, in app: XCUIApplication) {
        activate(back)
        XCTAssertTrue(wait(for: play, label: "Play", timeout: 3), play.label)
        settle(2)
        XCTAssertEqual(play.label, "Play")
        XCTAssertTrue(sceneText(in: app).contains("11:"), sceneText(in: app))
    }

    func testReduceMotionMovesInWholeHours() {
        continueAfterFailure = false
        let app = launch(["--demo-tab=schedule", "--demo-light", "--demo-reduce-motion"], language: "en")
        openReplay(in: app)
        let play = element("replay-play", in: app), timeline = element("replay-timeline", in: app)
        settle(2)
        scrub(timeline, toHour: 8.7)
        XCTAssertTrue(wait(forScene: ":00", in: app), sceneText(in: app))
        activate(play)
        settle(3.4)
        activate(play)
        XCTAssertTrue(wait(forScene: ":00", in: app), sceneText(in: app))
        settle(1)
        capture("50 Reduce Motion", app)
    }

    #if os(iOS)
    func testLargestText() {
        continueAfterFailure = false
        let app = launch([
            "--demo-tab=schedule", "--demo-light",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ], language: "en")
        let calendar = element("schedule-calendar-summary", in: app)
        XCTAssertTrue(calendar.waitForExistence(timeout: 8))
        XCTAssertEqual(calendar.frame.height, element("schedule-timed-summary", in: app).frame.height, accuracy: 0.5,
                       "Both column headings use the same text size.")
        openReplay(in: app)
        settle(2)
        capture("60 Largest text", app)
        // The room keeps a usable height, and the page scrolls to the rest.
        assertRoom(in: app, minimumHeight: 199)
        element("replay-label", in: app).swipeUp()
        settle(1)
        scrub(element("replay-timeline", in: app), toHour: 9.2)
        settle(1)
        capture("61 Largest text controls", app)
        assertControlsClearTheMiniTimer(in: app)
    }

    private func assertRoom(in app: XCUIApplication, minimumHeight: CGFloat) {
        let room = element("replay-room", in: app).frame
        XCTAssertGreaterThanOrEqual(room.minY, app.navigationBars.firstMatch.frame.maxY, "\(room)")
        XCTAssertGreaterThanOrEqual(room.height, minimumHeight, "\(room)")
    }

    /// A running timer keeps its bar above the tabs. It must not cover the controls.
    private func assertControlsClearTheMiniTimer(in app: XCUIApplication) {
        let bar = app.buttons["mini-timer-open"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 4))
        let bottom = bar.frame.minY - 4
        for id in ["replay-back", "replay-play", "replay-forward", "replay-timeline", "replay-label"] {
            let part = element(id, in: app)
            XCTAssertTrue(part.isHittable, id)
            XCTAssertLessThanOrEqual(part.frame.maxY, bottom, id)
        }
    }
    #endif

    // MARK: - Helpers

    private func launch(_ arguments: [String], language: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-schedule", "--demo-replay", "--demo-no-live-activity",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN"
        ] + arguments
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launch()
        #endif
        return app
    }

    private func openSchedule(in app: XCUIApplication) {
        #if os(macOS)
        activate(element("sidebar-schedule", in: app))
        #else
        // Every test launches on Schedule, so iPad, which has no tab bar element, never needs the tab.
        if !element("schedule-date", in: app).waitForExistence(timeout: 3) {
            activate(app.tabBars.buttons.element(boundBy: 0))
        }
        #endif
    }

    private func openReplay(in app: XCUIApplication) {
        openSchedule(in: app)
        let entry = element("schedule-replay", in: app)
        XCTAssertTrue(element("schedule-date", in: app).waitForExistence(timeout: 8))
        if !entry.exists { moveDay(in: app, forward: false) }
        let shown = entry.waitForExistence(timeout: 5)
        settle(0.6)
        capture("00 Ended day bar", app)
        XCTAssertTrue(shown)
        activate(entry)
        XCTAssertTrue(element("replay-play", in: app).waitForExistence(timeout: 5))
    }

    private func moveDay(in app: XCUIApplication, forward: Bool) {
        #if os(macOS)
        activate(element(forward ? "schedule-next" : "schedule-previous", in: app))
        #else
        // Swipe across the middle of the visible timeline. The pinned header and the timer bar sit inside the scroll
        // frame and do not page; with the largest text on a small screen they cover most of it.
        let timeline = app.scrollViews["schedule-scroll"].firstMatch, frame = timeline.frame
        let header = element("schedule-calendar-summary", in: app)
        let timer = app.buttons["mini-timer-open"].firstMatch
        let top = header.exists ? max(frame.minY, header.frame.maxY) : frame.minY
        let bottom = timer.exists ? min(frame.maxY, timer.frame.minY) : frame.maxY
        let row = ((top + bottom) / 2 - frame.minY) / frame.height
        let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: forward ? 0.83 : 0.17, dy: row))
        let end = timeline.coordinate(withNormalizedOffset: CGVector(dx: forward ? 0.17 : 0.83, dy: row))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        #endif
    }

    private func scrub(_ timeline: XCUIElement, toHour hour: Double) {
        // The touch area reaches 9 points past the bar on each side.
        let frame = timeline.frame, left = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        func point(_ hour: Double) -> XCUICoordinate {
            left.withOffset(CGVector(dx: 9 + (frame.width - 18) * hour / 24, dy: 0))
        }
        let start = point(5), end = point(hour)
        #if os(macOS)
        start.click(forDuration: 0.05, thenDragTo: end)
        #else
        start.press(forDuration: 0.05, thenDragTo: end)
        #endif
    }

    private func sceneText(in app: XCUIApplication) -> String {
        element("replay-room", in: app).label
    }

    private func wait(forScene text: String, in app: XCUIApplication) -> Bool {
        wait { self.sceneText(in: app).contains(text) }
    }

    private func wait(for button: XCUIElement, label: String, timeout: TimeInterval) -> Bool {
        wait(timeout: timeout) { button.label == label }
    }

    private func wait(timeout: TimeInterval = 4, until condition: () -> Bool) -> Bool {
        becomesTrue(within: timeout, condition)
    }

    /// Lets the picture catch up before a screenshot. The room has nothing for XCTest to wait on.
    private func settle(_ seconds: TimeInterval) {
        _ = XCTWaiter.wait(for: [expectation(description: "settle")], timeout: seconds)
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.debugDescription)
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        attachPage(name, app)
    }
}

#if os(macOS)
extension YishiDayReplayUITests {
    private func assertReplayCommand(isEnabled: Bool, chinese: Bool, in app: XCUIApplication) {
        let bar = app.menuBars.menuBarItems
        let view = bar["View"].exists ? bar["View"] : bar["显示"]
        // A Mac with an auto-hidden menu bar exposes menu items with zero-sized frames.
        let window = app.mainTestWindow
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 0, dy: -window.frame.minY)).hover()
        view.assertHittable()
        view.click()
        let item = view.menus.firstMatch.menuItems[chinese ? "回放这一天" : "Replay Day"]
        XCTAssertTrue(item.waitForExistence(timeout: 4), view.debugDescription)
        XCTAssertEqual(item.isEnabled, isEnabled)
        app.typeKey(.escape, modifierFlags: [])
    }

    private func exerciseKeyboard(in app: XCUIApplication, play: XCUIElement, chinese: Bool) {
        let before = sceneText(in: app)
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(wait { self.sceneText(in: app) != before })
        app.typeKey(.leftArrow, modifierFlags: [])
        XCTAssertTrue(wait { self.sceneText(in: app) == before }, "\(sceneText(in: app)), \(before)")
        app.typeKey(.space, modifierFlags: [])
        XCTAssertTrue(wait(for: play, label: chinese ? "暂停" : "Pause", timeout: 3))
        app.typeKey(.space, modifierFlags: [])
        XCTAssertTrue(wait(for: play, label: chinese ? "播放" : "Play", timeout: 3))
    }
}
#endif
