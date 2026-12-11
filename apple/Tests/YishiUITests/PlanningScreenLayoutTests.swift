#if os(macOS) && DEBUG
import AppKit
import SwiftUI
import Testing
import YishiCore
import YishiUI

@MainActor
struct PlanningScreenLayoutTests {
    @Test func longPlanFitsTheDefaultMacWindow() {
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let store = InMemoryFocusStore(initialSnapshot: FocusSeedData.makeInitialSnapshot(now: now))
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: store)
        let view = PlanningScreenView(engine: engine, overrideNow: now, onLaunchFocus: {})
            .frame(width: 840 - 218)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = .intrinsicContentSize
        #expect(host.fittingSize.height <= 640)
    }
}
#endif
