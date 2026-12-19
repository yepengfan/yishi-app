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

    @Test("An active pip stays hollow with or without elapsed progress",
          arguments: [nil, 0, 0.5, 1] as [Double?])
    func activePipIsHollow(progress: Double?) throws {
        let pip = EffortPip(id: 0, kind: .active, activeFillFraction: progress)
        let rendered = ImageRenderer(content: TaskEffortDots(pips: [pip], activeInk: .white, diameter: 6))
        let expected = ImageRenderer(content: Circle().strokeBorder(.white, lineWidth: 0.6).frame(width: 6, height: 6))
        rendered.scale = 3
        expected.scale = 3
        let pixels = try #require(rendered.cgImage?.dataProvider?.data)
        let ringPixels = try #require(expected.cgImage?.dataProvider?.data)
        #expect(pixels == ringPixels)
    }
}
