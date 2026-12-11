#if os(macOS)
import AppKit
import SwiftUI
import Testing
import YishiCore
import YishiUI

@MainActor
struct FocusScreenLayoutTests {
    @Test("The native split view reaches the bottom of a compact Focus window")
    func focusSplitViewFillsCompactMacWindow() throws {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let task = TaskItem(title: "Read a chapter", estimatedPomodoros: 6, createdAt: now)
        let engine = PomodoroEngine(
            clock: ManualFocusClock(initialDate: now),
            store: InMemoryFocusStore(initialSnapshot: FocusStoreSnapshot(tasks: [task], selectedTaskID: task.id))
        )
        let controller = NSHostingController(rootView: YishiRootView(engine: engine))
        let compactFrame = CGRect(x: 0, y: 0, width: 840, height: 640)
        let window = NSWindow(
            contentRect: compactFrame,
            styleMask: [.titled, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.toolbar = NSToolbar()
        window.toolbarStyle = .unified
        window.contentViewController = controller
        window.setFrame(compactFrame, display: false)
        controller.view.layoutSubtreeIfNeeded()

        let splitView = try #require(findSplitView(in: controller.view))
        let frameInWindow = splitView.convert(splitView.bounds, to: nil)
        #expect(abs(frameInWindow.minY) < 1)
    }

    private func findSplitView(in view: NSView) -> NSSplitView? {
        if let splitView = view as? NSSplitView { return splitView }
        return view.subviews.lazy.compactMap { findSplitView(in: $0) }.first
    }
}
#endif
