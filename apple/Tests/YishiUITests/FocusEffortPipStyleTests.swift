import SwiftUI
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct FocusEffortPipStyleTests {
    @Test("Completed focus pips use the focus accent in both appearances", arguments: [ColorScheme.light, .dark])
    func completedPipsUseFocusAccent(scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme

        let completed = TaskEffortDots(pips: [.init(id: 0, kind: .completed)]).ink.resolve(in: environment)
        #expect(completed == YishiPalette.focus.resolve(in: environment))
    }

    @Test("Compact timers use the current phase accent", arguments: [ColorScheme.light, .dark])
    func compactTimerAccents(scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let cases: [(PomodoroPhase, Color)] = [
            (.ready, YishiPalette.focus), (.focusing, YishiPalette.focus), (.paused, YishiPalette.focus),
            (.breakTime, YishiPalette.overrun), (.breakOver, YishiPalette.overrun), (.overrun, YishiPalette.overrun),
        ]
        for (phase, expected) in cases {
            #expect(CompactTimerStyle.accent(for: phase).resolve(in: environment) == expected.resolve(in: environment))
        }
        let pausedOverrun = CompactTimerStyle.accent(for: .paused, pausedInOverrun: true).resolve(in: environment)
        #expect(pausedOverrun == YishiPalette.overrun.resolve(in: environment))
    }
}
