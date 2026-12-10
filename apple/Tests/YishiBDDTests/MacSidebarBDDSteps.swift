import Foundation
import Testing
@testable import YishiCore

@MainActor
enum MacSidebarBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the macOS sidebar starts in full mode") { world, _ in
            #expect(world.macSidebar == .full)
        }
        try registry.register("I use the sidebar footer button") { world, _ in
            world.macSidebar = world.macSidebar.togglingRail()
        }
        try registry.register("I (hide|show) the macOS sidebar") { world, captures in
            world.macSidebar = world.macSidebar.settingVisible(captures[0] == "show")
        }
        try registry.register("I reload the local sidebar preference") { world, _ in
            let suite = "YishiBDD.Sidebar.\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            defaults.set(world.macSidebar.rawValue, forKey: MacSidebarState.devicePreferenceKey)
            let reopened = try #require(UserDefaults(suiteName: suite))
            let stored = try #require(reopened.string(forKey: MacSidebarState.devicePreferenceKey))
            let deviceMode = try #require(MacSidebarState(rawValue: stored))
            world.macSidebar = MacSidebarState.restored(scene: nil, deviceDefault: deviceMode)
        }
        try registry.register("the macOS sidebar is in (full|rail|hidden) mode") { world, captures in
            if captures[0] == "hidden" {
                #expect(!world.macSidebar.isVisible)
            } else {
                #expect(world.macSidebar.rawValue == captures[0])
            }
        }
        try registry.register("the macOS sidebar Focus badge is \"([^\"]+)\"") { world, captures in
            #expect(world.engine.sidebarFocusBadge().text == captures[0])
        }
        try registry.register("the timer shortcut away from Focus is (present|absent)") { world, captures in
            let badge = world.engine.sidebarFocusBadge()
            #expect(badge.showsCapsule(sidebar: world.macSidebar, isOnFocus: false) == (captures[0] == "present"))
        }
        try registry.register("I select \"([^\"]+)\" from the macOS sidebar") { world, captures in
            let queue = try world.queue(named: captures[0])
            world.macDestination = .queue(queue.id)
        }
        try registry.register("I open the macOS Queue deep link") { world, _ in
            let url = try #require(URL(string: "yishi://queue"))
            world.macDestination = try #require(MacSidebarDestination(url: url))
        }
        try registry.register("the macOS destination is the Queue overview") { world, _ in
            #expect(world.macDestination == .queueOverview)
        }
        try registry.register(
            "the macOS queue row for \"([^\"]+)\" shows \"([^\"]+)\" and is (met|unmet)"
        ) { world, captures in
            let evaluation = try world.queueEvaluation(named: captures[0])
            #expect(evaluation.sidebarBudgetText == captures[1])
            #expect(evaluation.isBudgetMet == (captures[2] == "met"))
        }
        try registry.register("the Focus ribbon keeps its anchored time when the macOS sidebar changes width") { world, _ in
            let now = world.clock.now()
            let start = now.addingTimeInterval(-6 * 3600)
            let bounds = start...start.addingTimeInterval(18 * 3600)
            for anchor in [now, now.addingTimeInterval(-45 * 60)] {
                for width in [605.0, 669.0, 823.0] {
                    let layout = DayTimelineEngine.RibbonScrollLayout(viewportWidth: width, bounds: bounds)
                    let restored = layout.date(atOffset: layout.offset(for: anchor))
                    #expect(abs(restored.timeIntervalSince(anchor)) < 0.001)
                }
            }
        }
    }
}
