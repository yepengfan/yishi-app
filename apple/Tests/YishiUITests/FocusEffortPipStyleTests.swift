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
}
