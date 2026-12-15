#if os(macOS) && DEBUG
import AppKit
import SwiftUI
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct PlanningScreenLayoutTests {
    @Test(arguments: [CGFloat(245), CGFloat(350)])
    func listUsesOnlyItsContentHeight(contentHeight: CGFloat) throws {
        let viewport = CGRect(x: 0, y: 0, width: 340, height: 280)
        let list = PlanningTaskScrollView(
            target: .constant(nil),
            onUserInteraction: {},
            header: { EmptyView() },
            rows: { Color.clear.frame(height: contentHeight) },
            footer: { EmptyView() }
        )
        let controller = NSHostingController(rootView: list.frame(width: viewport.width, height: viewport.height))
        let window = NSWindow(
            contentRect: viewport, styleMask: [.titled], backing: .buffered, defer: false
        )
        window.contentViewController = controller
        controller.view.frame = viewport
        controller.view.layoutSubtreeIfNeeded()
        let scrollView = try #require(nativeScrollView(in: controller.view))
        let document = try #require(scrollView.documentView)
        let visibleHeight = scrollView.documentVisibleRect.height
        // The hosting window can offer a different native viewport on different macOS versions.
        try #require(visibleHeight > 0)
        try #require((contentHeight < visibleHeight) == (contentHeight < viewport.height))
        let actualScrollTravel = max(0, document.frame.height - visibleHeight)
        let expectedScrollTravel = max(0, contentHeight - visibleHeight)
        #expect(abs(actualScrollTravel - expectedScrollTravel) <= 1, "Document: \(document.frame), viewport: \(visibleHeight)")
    }

    private func nativeScrollView(in view: NSView) -> NSScrollView? {
        if let scrollView = view as? NSScrollView { return scrollView }
        return view.subviews.lazy.compactMap { nativeScrollView(in: $0) }.first
    }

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
