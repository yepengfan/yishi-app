#if os(macOS)
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct MenuBarTimerLabelTests {
    @Test
    func liveMenuBarLabelKeepsTimelineViewOutOfStatusItemRendering() {
        let engine = PomodoroEngine(store: InMemoryFocusStore())
        let label = YishiMenuBarTimerLabel(engine: engine)
        #expect(!String(reflecting: type(of: label.body)).contains("TimelineView"))
    }
}
#endif
