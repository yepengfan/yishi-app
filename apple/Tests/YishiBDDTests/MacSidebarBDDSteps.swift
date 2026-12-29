import Foundation
import Testing
@testable import YishiCore

@MainActor
enum MacSidebarBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the macOS sidebar is (shown|hidden)") { world, captures in
            let effective = world.macSidebar.effective(
                timerPresented: world.macTimerPresented, inspectorNeedsSpace: world.macInspectorNeedsSpace
            )
            #expect(effective.isVisible == (captures[0] == "shown"))
        }
        try registry.register("the saved macOS sidebar preference is (shown|hidden)") { world, captures in
            world.macSidebar = captures[0] == "shown" ? .full : .hidden
        }
        try registry.register("I (hide|show) the macOS sidebar") { world, captures in
            if let change = world.macSidebar.visibilityChange(to: captures[0] == "show") {
                world.macSidebar = change
            }
        }
        try registry.register("I reload the local sidebar preference") { world, _ in
            world.macSidebar = try reloadPreference(world.macSidebar.rawValue)
        }
        try registry.register("the local macOS sidebar preference was \"([^\"]+)\"") { world, captures in
            world.macSidebar = try reloadPreference(captures[0])
        }
        try registry.register("I (open|close) the (timer|narrow inspector) on macOS") { world, captures in
            let presented = captures[0] == "open"
            if captures[1] == "timer" {
                world.macTimerPresented = presented
            } else {
                world.macInspectorNeedsSpace = presented
            }
        }
        try registry.register("the Tasks row in the macOS sidebar shows (?:no number|\"([0-9]+)\")") { world, captures in
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .gmt
            let expected = captures.first.flatMap { $0.isEmpty ? nil : $0 }
            #expect(world.engine.sidebarTasksBadge(calendar: calendar) == expected)
        }
        try registry.register("I select \"([^\"]+)\" from the macOS Queue page") { world, captures in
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
            "the Queue card for \"([^\"]+)\" shows \"([^\"]+)\" and is (met|unmet)"
        ) { world, captures in
            let evaluation = try world.queueEvaluation(named: captures[0])
            #expect(FocusText.budgetProgress(
                spent: evaluation.cycleSpentMinutes, target: evaluation.cycleTargetMinutes
            ) == captures[1])
            #expect(evaluation.isBudgetMet == (captures[2] == "met"))
        }
        try registry.register("the Focus ribbon keeps its anchored time when the macOS sidebar changes width") { world, _ in
            let now = world.clock.now()
            let start = now.addingTimeInterval(-6 * 3600)
            let bounds = start...start.addingTimeInterval(18 * 3600)
            for anchor in [now, now.addingTimeInterval(-45 * 60)] {
                for width in [605.0, 823.0] {
                    let layout = DayTimelineEngine.RibbonScrollLayout(viewportWidth: width, bounds: bounds)
                    let restored = layout.date(atOffset: layout.offset(for: anchor))
                    #expect(abs(restored.timeIntervalSince(anchor)) < 0.001)
                }
            }
        }
    }

    private static func reloadPreference(_ value: String) throws -> MacSidebarState {
        let suite = "YishiBDD.Sidebar.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(value, forKey: MacSidebarState.devicePreferenceKey)
        let reopened = try #require(UserDefaults(suiteName: suite))
        let stored = try #require(reopened.string(forKey: MacSidebarState.devicePreferenceKey))
        return MacSidebarState.restored(scene: nil, deviceDefault: stored)
    }
}
