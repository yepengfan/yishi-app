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
            world.macSidebar = try #require(MacSidebarState(rawValue: world.macSidebar.rawValue))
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
    }
}
