import Foundation
import Testing
@testable import YishiCore

@MainActor
struct MacSidebarTests {
    @Test(arguments: [MacSidebarState.full, .rail])
    func hiddenStateRoundTripsAndRestoresVisibleMode(visible: MacSidebarState) {
        let hidden = visible.settingVisible(false)
        #expect(!hidden.isVisible)
        #expect(hidden.settingVisible(false) == hidden)
        #expect(hidden.togglingRail() == hidden)
        #expect(MacSidebarState(rawValue: hidden.rawValue)?.settingVisible(true) == visible)
        #expect(visible.settingVisible(true) == visible)
    }

    @Test
    func sidebarSeedsNewWindowsAndIgnoresRedundantVisibilityCallbacks() {
        let first = MacSidebarState.restored(scene: nil, deviceDefault: .rail)
        let second = MacSidebarState.restored(scene: "full", deviceDefault: .rail)
        #expect(first == .rail)
        #expect(second == .full)
        #expect(first.visibilityChange(to: true) == nil)
        let hidden = first.visibilityChange(to: false)
        #expect(hidden == .hiddenRail)
        #expect(hidden?.visibilityChange(to: false) == nil)
        #expect(hidden?.visibilityChange(to: true) == .rail)
        #expect(MacSidebarState.restored(scene: second.rawValue, deviceDefault: .hiddenRail) == .full)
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
    func footerTogglesFullAndRail() {
        #expect(MacSidebarState.full.togglingRail() == .rail)
        #expect(MacSidebarState.rail.togglingRail() == .full)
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
        ("yishi://focus", MacSidebarDestination.focus),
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
    func timerBadgeFollowsTheEngineAndCapsuleRequiresHiddenSidebarAwayFromFocus() throws {
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 0))
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        engine.selectDuration(minutes: 27)
        #expect(engine.sidebarFocusBadge().text == "27m")
        #expect(!engine.sidebarFocusBadge().isLive)
        let queue = try #require(engine.addQueue(name: "Reading", cadence: .weekly(targetMinutes: 180),
                                                   firstItemTitle: "Chapter 1"))
        engine.launchFocus(onQueueID: queue.id)
        clock.advance(by: 65)
        let badge = engine.sidebarFocusBadge()
        #expect(badge.text == "25:55")
        #expect(badge.isLive)
        #expect(badge.taskTitle == "Chapter 1")
        #expect(!badge.showsCapsule(sidebar: .full, isOnFocus: false))
        #expect(!badge.showsCapsule(sidebar: .rail, isOnFocus: false))
        #expect(!badge.showsCapsule(sidebar: .hiddenRail, isOnFocus: true))
        #expect(badge.showsCapsule(sidebar: .hiddenRail, isOnFocus: false))
        engine.pauseFocus()
        clock.advance(by: 30)
        #expect(engine.sidebarFocusBadge().text == "25:55")
        #expect(!engine.sidebarFocusBadge().showsCapsule(sidebar: .hiddenRail, isOnFocus: false))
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
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_765_171_200))
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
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
