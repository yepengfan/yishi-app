#if os(macOS)
import AppKit
import SwiftUI
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct MacSidebarSwapTests {
    @Test("The sidebar button stays over the sidebar when the page after the timer is laid out early")
    func sidebarButtonAfterEarlyLayout() async throws {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        let state = TimerPageState()
        let host = EarlyLayoutHost(rootView: SidebarSwap(engine: engine, state: state))
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 640)
        let window = NSWindow(
            contentRect: frame, styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.toolbar = NSToolbar()
        window.toolbarStyle = .unified
        window.contentView = host
        window.setFrame(frame, display: false)
        defer { window.close() }

        try await settle(window)
        try await openAndCloseTimer(state, in: host)
        let normal = try #require(sidebarButton(in: window))
        #expect(normal.maxX < MacWindowLayout.sidebarWidth)

        for round in 1...2 {
            try await openAndCloseTimer(state, in: host, laysOutEarly: true)
            #expect(host.earlyLayouts == round)
            #expect(sidebarButton(in: window) == normal)

            let size = window.frame.size
            window.setContentSize(CGSize(width: 1100, height: 700))
            try await settle(window)
            #expect(try #require(splitView(in: host)).frame.size == host.frame.size)
            window.setFrame(CGRect(origin: .zero, size: size), display: false)
            try await settle(window)
        }
    }

    private func openAndCloseTimer(
        _ state: TimerPageState, in host: EarlyLayoutHost, laysOutEarly: Bool = false
    ) async throws {
        let window = try #require(host.window)
        state.isTimerPresented = true
        try await settle(window)
        host.laysOutInsertedView = laysOutEarly
        state.isTimerPresented = false
        try await settle(window)
    }

    private func settle(_ window: NSWindow) async throws {
        for _ in 0..<12 {
            try await Task.sleep(for: .milliseconds(25))
            window.layoutIfNeeded()
        }
    }

    private func splitView(in view: NSView) -> NSSplitView? {
        view as? NSSplitView ?? view.subviews.lazy.compactMap(splitView).first
    }

    private func sidebarButton(in window: NSWindow) -> CGRect? {
        let item = window.toolbar?.items.first { $0.itemIdentifier.rawValue.hasSuffix("toggleSidebar") }
        return item?.view.map { $0.convert($0.bounds, to: nil) }
    }
}

@MainActor @Observable
private final class TimerPageState {
    var isTimerPresented = false
}

private struct SidebarSwap: View {
    let engine: PomodoroEngine
    let state: TimerPageState
    @State private var destination = MacSidebarDestination.settings
    private let defaults = SidebarSwap.freshDefaults()

    private static func freshDefaults() -> UserDefaults {
        let name = "MacSidebarSwapTests"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    var body: some View {
        MacSidebarNavigation(
            engine: engine, destination: $destination, isTimerPresented: state.isTimerPresented,
            isTaskInspectorPresented: false, onChooseScheduleAgain: {},
            page: { Text(verbatim: state.isTimerPresented ? "Timer" : "Page") }
        )
        .environment(\.restoresMacSidebarScene, false)
        .defaultAppStorage(defaults)
    }
}

/// Lays a new view out as soon as it is in the window, before SwiftUI removes the view it replaces.
private final class EarlyLayoutHost: NSHostingView<SidebarSwap> {
    /// Applies to the next inserted view only.
    var laysOutInsertedView = false
    private(set) var earlyLayouts = 0

    override func addSubview(_ view: NSView, positioned place: NSWindow.OrderingMode, relativeTo otherView: NSView?) {
        super.addSubview(view, positioned: place, relativeTo: otherView)
        guard laysOutInsertedView else { return }
        laysOutInsertedView = false
        earlyLayouts += 1
        view.layoutSubtreeIfNeeded()
        markForLayout(view)
    }

    /// SwiftUI can change the new page again before the old one leaves.
    private func markForLayout(_ view: NSView) {
        view.needsLayout = true
        view.subviews.forEach(markForLayout)
    }
}
#endif
