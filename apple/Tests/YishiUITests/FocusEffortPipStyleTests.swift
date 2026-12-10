import SwiftUI
import Testing
@testable import YishiUI

@MainActor
struct FocusEffortPipStyleTests {
    @Test("Completed focus pips use the focus accent in both appearances", arguments: [ColorScheme.light, .dark])
    func completedPipsUseFocusAccent(scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme

        let completed = FocusScreenView.pipColor(for: .completed).resolve(in: environment)
        #expect(completed == YishiPalette.focus.resolve(in: environment))
    }

    @Test("An active Focus pip is distinct from completed dots and estimated rings")
    func activePipUsesDifferentSymbol() {
        #expect(FocusScreenView.pipSymbol(for: .completed) == "circle.fill")
        let active = FocusScreenView.pipSymbol(for: .active)
        #expect(active != FocusScreenView.pipSymbol(for: .completed))
        #expect(active != FocusScreenView.pipSymbol(for: .remaining))
        #expect(FocusScreenView.pipSymbol(for: .remaining) == "circle.dashed")
    }
}
