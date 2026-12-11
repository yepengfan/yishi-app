#if os(macOS) && DEBUG
import AppKit
import SwiftUI
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct PlanningScreenLayoutTests {
    @Test func longPlanFitsTheDefaultMacWindow() throws {
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let store = InMemoryFocusStore(initialSnapshot: FocusSeedData.makeInitialSnapshot(now: now))
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: store)
        let viewport = CGRect(x: 0, y: 0, width: 840 - 218, height: 640)
        let plan = PlanningScreenView(engine: engine, overrideNow: now, onLaunchFocus: { _ in })
        let host = NSHostingView(rootView: plan.frame(width: viewport.width))
        host.sizingOptions = .intrinsicContentSize
        #expect(host.fittingSize.height <= viewport.height)

        var frames: [PlanningColumnBounds.Column: CGRect] = [:]
        let page = plan
            .frame(width: viewport.width, height: viewport.height)
            .overlayPreferenceValue(PlanningColumnBounds.self) { columns in
                GeometryReader { geometry in
                    frames = columns.mapValues { geometry[$0] }
                    return Color.clear
                }
            }
        let controller = NSHostingController(rootView: page)
        let window = NSWindow(
            contentRect: viewport, styleMask: [.titled], backing: .buffered, defer: false
        )
        window.contentViewController = controller
        controller.view.layoutSubtreeIfNeeded()
        for column in [PlanningColumnBounds.Column.radar, .list] {
            let frame = try #require(frames[column])
            #expect(!frame.isEmpty)
            #expect(viewport.contains(frame))
        }
    }
}
#endif
