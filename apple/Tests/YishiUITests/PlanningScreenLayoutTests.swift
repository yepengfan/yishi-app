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

    @Test("With later tasks only, the card starts level with the radar, and a data notice still shows")
    func laterTasksAlone() throws {
        #expect(try roomAboveList(hasUndatedTask: true, hasNotice: false) > 10)
        #expect(try roomAboveList(hasUndatedTask: false, hasNotice: false) == 0)
        #expect(try roomAboveList(hasUndatedTask: false, hasNotice: true) > 50)
    }

    private func roomAboveList(hasUndatedTask: Bool, hasNotice: Bool) throws -> CGFloat {
        let suite = "PlanningScreenLayoutTests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let sync = SyncMonitor(defaults: try #require(UserDefaults(suiteName: suite)))
        if hasNotice { sync.accountFound(isSame: false) }
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        engine.addTask(title: "Later", deadline: now.addingTimeInterval(3 * 86_400))
        if hasUndatedTask { engine.addTask(title: "No date") }
        let page = PlanningScreenView(engine: engine, overrideNow: now, onLaunchFocus: { _ in })
        let controller = NSHostingController(rootView: page.environment(sync).frame(width: 622, height: 640))
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 622, height: 640), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.contentViewController = controller
        controller.view.layoutSubtreeIfNeeded()
        return try #require(nativeScrollView(in: controller.view)).contentInsets.top
    }
}
#endif
