import Foundation
import Testing
@testable import YishiCore

@MainActor
struct MacSidebarTests {
    @Test
    func sidebarOnlyShowsOrHides() {
        #expect(MacSidebarState.allCases == [.full, .hidden])
        #expect(MacSidebarState.full.visibilityChange(to: true) == nil)
        #expect(MacSidebarState.full.visibilityChange(to: false) == .hidden)
        #expect(MacSidebarState.hidden.visibilityChange(to: false) == nil)
        #expect(MacSidebarState.hidden.visibilityChange(to: true) == .full)
    }

    @Test(arguments: [("rail", MacSidebarState.full), ("hiddenRail", .hidden), ("hiddenFull", .hidden)])
    func legacyPreferencesRestoreFromDeviceAndScene(rawValue: String, expected: MacSidebarState) {
        #expect(MacSidebarState.restored(scene: nil, deviceDefault: rawValue) == expected)
        #expect(MacSidebarState.restored(scene: rawValue, deviceDefault: "unknown") == expected)
    }

    @Test
    func aValidScenePreferenceOverridesTheDevicePreference() {
        #expect(MacSidebarState.restored(scene: "full", deviceDefault: "hiddenFull") == .full)
        #expect(MacSidebarState.restored(scene: "invalid", deviceDefault: "hiddenFull") == .hidden)
        #expect(MacSidebarState.restored(scene: nil, deviceDefault: "invalid") == .full)
    }

    @Test(arguments: MacSidebarState.allCases)
    func timerTemporarilyHidesSidebarAndRestoresPreference(preference: MacSidebarState) {
        #expect(preference.effective(timerPresented: true, inspectorNeedsSpace: false) == .hidden)
        #expect(preference.effective(timerPresented: false, inspectorNeedsSpace: false) == preference)
    }

    @Test(arguments: MacSidebarState.allCases)
    func narrowInspectorTemporarilyHidesSidebarAndRestoresPreference(preference: MacSidebarState) {
        #expect(preference.effective(timerPresented: false, inspectorNeedsSpace: true) == .hidden)
        #expect(preference.effective(timerPresented: false, inspectorNeedsSpace: false) == preference)
    }

    @Test(arguments: [0.0, 0.25, 0.99, -0.25])
    func menuBarRefreshTargetsNextWallClockSecond(offset: TimeInterval) {
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSinceReferenceDate: offset))
        let delay = MenuBarTimerRefresh.delayToNextSecond(after: clock.now())
        #expect(delay > 0 && delay <= 1)
        clock.advance(by: delay)
        #expect(clock.now().timeIntervalSinceReferenceDate == floor(offset) + 1)
    }

    @Test
    func queueDeepLinkReplacesAQueueDetailWithTheOverview() throws {
        let queueID = UUID()
        var destination = MacSidebarDestination.queue(queueID)
        #expect(destination.queueID == queueID)

        let url = try #require(URL(string: "yishi://queue"))
        destination = try #require(MacSidebarDestination(url: url))
        #expect(destination == .queueOverview)
        #expect(destination.queueID == nil)
    }

    @Test(arguments: [
        ("yishi://focus", nil as MacSidebarDestination?),
        ("yishi://planning", .planning),
        ("yishi://tasks", .planning),
        ("yishi://queue", .queueOverview),
        ("yishi://unknown", nil),
        ("https://queue", nil),
    ])
    func sidebarDeepLinkResolvesToAnExplicitPage(link: String, expected: MacSidebarDestination?) throws {
        let url = try #require(URL(string: link))
        #expect(MacSidebarDestination(url: url) == expected)
    }

    @Test
    func planningBadgeCountsOnlyOpenTasks() throws {
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 0))
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        #expect(engine.sidebarPlanningBadge == "0")
        let first = try #require(engine.addTask(title: "First"))
        _ = engine.addTask(title: "Second")
        #expect(engine.sidebarPlanningBadge == "2")
        _ = engine.completeTask(first.id)
        #expect(engine.sidebarPlanningBadge == "1")
    }

    @Test
    func budgetBadgesUsePeriodAndWeeklyTotalsWithExactProgress() throws {
        // The budget goes by local weeks. Start in the middle of one, so that both blocks count for the same week.
        let week = try #require(Calendar.current.dateInterval(of: .weekOfYear, for: Date(timeIntervalSince1970: 1_765_171_200)))
        let clock = ManualFocusClock(initialDate: week.start.addingTimeInterval(3.5 * 86_400))
        let engine = PomodoroEngine(
            clock: clock, store: InMemoryFocusStore(), settings: FocusSettings(endBehavior: .keepCounting)
        )
        let queue = try #require(engine.addQueue(name: "Reading", cadence: .weekly(targetMinutes: 180),
                                                   firstItemTitle: "Chapter 1"))
        let empty = try #require(engine.queueEvaluation(for: queue.id))
        #expect(empty.sidebarBudgetText == "0m / 3h")
        #expect(empty.cycleProgress == 0)
        #expect(!empty.isBudgetMet)
        engine.launchFocus(onQueueID: queue.id)
        clock.advance(by: 75 * 60)
        _ = engine.stopFocusSession()
        let partial = try #require(engine.queueEvaluation(for: queue.id))
        #expect(partial.sidebarBudgetText == "1h 15m / 3h")
        #expect(partial.cycleProgress == 75.0 / 180.0)
        #expect(engine.weeklyQueueSummary().sidebarBudgetText == "1h 15m / 3h")
        engine.launchFocus(onQueueID: queue.id)
        clock.advance(by: 110 * 60)
        _ = engine.stopFocusSession()
        let met = try #require(engine.queueEvaluation(for: queue.id))
        #expect(met.isBudgetMet)
        #expect(met.cycleProgress == 1)
    }
}
