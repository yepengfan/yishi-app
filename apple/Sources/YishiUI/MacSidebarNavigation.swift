#if os(macOS)
import AppKit
import SwiftUI
import YishiCore

enum MacWindowLayout {
    static let sidebarWidth: CGFloat = 218
    static let planningMinimumWidth: CGFloat = 550
    static let inspectorMinimumWidth: CGFloat = 310
    static let inspectorMaximumWidth: CGFloat = 420
    static let minimumWidth: CGFloat = 780
    static let inspectorWindowMinimumWidth = planningMinimumWidth + inspectorMinimumWidth + 2
}

extension EnvironmentValues {
    @Entry var taskInspectorMaxWidth: CGFloat = MacWindowLayout.inspectorMaximumWidth
    @Entry public var restoresMacSidebarScene: Bool = true
    #if DEBUG
    /// Tests close the timer page with an animation, which the app itself never does.
    @Entry public var animatesTimerClose = false
    #endif
}

struct MacSidebarNavigation<PageContent: View>: View {
    @Environment(\.restoresMacSidebarScene) private var restoresMacSidebarScene
    @AppStorage(MacSidebarState.devicePreferenceKey) private var deviceSidebar = MacSidebarState.full.rawValue
    @SceneStorage("macSidebarWindowState") private var sceneSidebar: String?
    @State private var sidebarReady = false
    @State private var windowWidth: CGFloat = 0
    @State private var visibleSidebarWidth: CGFloat = 0
    @State private var inspectorCollapsedSidebar = false
    @State private var settingsBottomWithoutSpacing: CGFloat?
    @Binding var destination: MacSidebarDestination

    let engine: PomodoroEngine
    let isTimerPresented: Bool
    let isTaskInspectorPresented: Bool
    let onChooseScheduleAgain: () -> Void
    @ViewBuilder let page: () -> PageContent

    init(
        engine: PomodoroEngine,
        destination: Binding<MacSidebarDestination>,
        isTimerPresented: Bool,
        isTaskInspectorPresented: Bool,
        onChooseScheduleAgain: @escaping () -> Void,
        @ViewBuilder page: @escaping () -> PageContent
    ) {
        self.onChooseScheduleAgain = onChooseScheduleAgain
        self.engine = engine
        self._destination = destination
        self.isTimerPresented = isTimerPresented
        self.isTaskInspectorPresented = isTaskInspectorPresented
        self.page = page
    }

    private var sidebar: MacSidebarState {
        MacSidebarState.restored(scene: restoresMacSidebarScene ? sceneSidebar : nil, deviceDefault: deviceSidebar)
    }

    private func setSidebar(_ mode: MacSidebarState) {
        guard mode != sidebar else { return }
        if restoresMacSidebarScene { sceneSidebar = mode.rawValue }
        deviceSidebar = mode.rawValue
    }

    private var sidebarFootprint: CGFloat {
        max(MacWindowLayout.sidebarWidth, visibleSidebarWidth) + 1
    }

    private var inspectorNeedsSidebarSpace: Bool {
        isTaskInspectorPresented && sidebar.isVisible &&
            windowWidth < MacWindowLayout.inspectorWindowMinimumWidth + sidebarFootprint
    }

    private var inspectorMaxWidth: CGFloat {
        let sidebarSpace = sidebar.isVisible && !inspectorHidesSidebar ? sidebarFootprint : 0
        let availableWidth = windowWidth - sidebarSpace - MacWindowLayout.planningMinimumWidth - 2
        return min(MacWindowLayout.inspectorMaximumWidth, max(MacWindowLayout.inspectorMinimumWidth, availableWidth))
    }

    private var inspectorHidesSidebar: Bool {
        isTaskInspectorPresented && (inspectorCollapsedSidebar || inspectorNeedsSidebarSpace)
    }

    private var visibility: Binding<NavigationSplitViewVisibility> {
        Binding {
            let effectiveSidebar = sidebar.effective(
                timerPresented: isTimerPresented, inspectorNeedsSpace: inspectorHidesSidebar
            )
            return effectiveSidebar.isVisible ? .all : .detailOnly
        } set: { visibility in
            guard sidebarReady, !isTimerPresented, !inspectorHidesSidebar else { return }
            // The native split view can report its collapsed state while removing the inspector.
            if inspectorCollapsedSidebar {
                if visibility != .detailOnly { inspectorCollapsedSidebar = false }
                return
            }
            guard let change = sidebar.visibilityChange(to: visibility != .detailOnly) else { return }
            setSidebar(change)
        }
    }

    private var selection: Binding<MacSidebarDestination?> {
        Binding {
            return destination.queueID == nil ? destination : .queueOverview
        } set: { selection in
            if let selection { destination = selection }
        }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: visibility) {
            sidebarContent
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { width in
                    if width > 0 { visibleSidebarWidth = width }
                })
                .navigationSplitViewColumnWidth(
                    min: MacWindowLayout.sidebarWidth, ideal: MacWindowLayout.sidebarWidth, max: 340
                )
        } detail: {
            page()
                .background {
                    SidebarCollapseBehavior()
                        .allowsHitTesting(false)
                }
                .environment(\.taskInspectorMaxWidth, inspectorMaxWidth)
                .navigationSplitViewColumnWidth(
                    min: MacWindowLayout.planningMinimumWidth, ideal: 620
                )
                .toolbar {
                    if !isTimerPresented && destination.queueID != nil {
                        ToolbarItem(placement: .navigation) {
                            Button(YishiTab.queue.title, systemImage: "chevron.backward") {
                                destination = .queueOverview
                            }
                            .accessibilityIdentifier("queue-overview-back")
                        }
                    }
                }
        }
        // The timer's detail-only split must not restore its collapsed column into Tasks.
        .id(isTimerPresented)
        // An animated change would keep the old split view in the window beside the new one.
        .transition(.identity)
        .frame(
            minWidth: isTaskInspectorPresented ? MacWindowLayout.inspectorWindowMinimumWidth : MacWindowLayout.minimumWidth,
            minHeight: 580
        )
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { windowWidth = $0 })
        .onChange(of: inspectorNeedsSidebarSpace) { _, needed in
            if needed { inspectorCollapsedSidebar = true }
        }
        .onChange(of: isTaskInspectorPresented) { _, presented in
            if presented { inspectorCollapsedSidebar = inspectorNeedsSidebarSpace }
        }
        .task(id: isTaskInspectorPresented) {
            guard !isTaskInspectorPresented, inspectorCollapsedSidebar else { return }
            // Let the split view restore visibility before accepting further native changes.
            await Task.yield()
            guard !Task.isCancelled else { return }
            inspectorCollapsedSidebar = false
        }
        .task {
            if restoresMacSidebarScene, sceneSidebar == nil { sceneSidebar = sidebar.rawValue }
            await Task.yield()
            guard !Task.isCancelled else { return }
            sidebarReady = true
        }
        .onChange(of: engine.queues.map(\.id)) { _, queueIDs in
            if let selectedQueueID = destination.queueID, !queueIDs.contains(selectedQueueID) {
                destination = .queueOverview
            }
        }
    }

    private var sidebarContent: some View {
        TimelineView(.everyMinute) { context in
            let queues = engine.queueEvaluations(at: context.date)
            let summary = BudgetedQueueEngine.weeklySummary(from: queues)
            GeometryReader { space in
                let viewport = space.frame(in: .global)
                let viewportHeight = viewport.height
                let spacing = max(0, viewportHeight - (settingsBottomWithoutSpacing ?? viewportHeight) - 16)
                List(selection: selection) {
                    ForEach([YishiTab.schedule, .tasks, .queue]) { tab in
                        sidebarRow(tab, summary: summary)
                            .modifier(ChooseAgainGesture(
                                isSelected: destination == tab.sidebarDestination,
                                action: tab == .schedule ? onChooseScheduleAgain : nil
                            ))
                            .tag(tab.sidebarDestination)
                    }

                    // Leave the remaining sidebar height before Settings without adding a destination.
                    Color.clear
                        .frame(height: spacing)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .selectionDisabled()
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)

                    sidebarRow(.settings, summary: nil)
                        .onGeometryChange(for: CGFloat.self) { geometry in
                            geometry.frame(in: .global).maxY
                        } action: { bottom in
                            // The measured position includes native row heights and List insets.
                            let measuredBottom = bottom - viewport.minY - spacing
                            if abs(measuredBottom - (settingsBottomWithoutSpacing ?? 0)) > 0.5 {
                                settingsBottomWithoutSpacing = measuredBottom
                            }
                        }
                        .tag(MacSidebarDestination.settings)
                }
                .listStyle(.sidebar)
            }
        }
    }

    private func sidebarRow(_ tab: YishiTab, summary: WeeklyQueueBudgetSummary?) -> some View {
        let badge: String? = switch tab {
        case .tasks: engine.sidebarPlanningBadge
        case .queue: summary?.sidebarBudgetText
        case .schedule, .settings: nil
        }
        let symbol = tab == .settings ? "gearshape" : tab.systemImage
        return HStack {
            Label(tab.title, systemImage: symbol)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let badge {
                Text(badge)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.title)
        .accessibilityValue(badge ?? "")
        .accessibilityIdentifier("sidebar-\(tab.rawValue)")
        .help(tab.title)
    }
}

/// Reports a click on a row that was already selected, leaving the list's own selection untouched.
private struct ChooseAgainGesture: ViewModifier {
    /// Read from the last render. The tap ends before the list writes a new selection,
    /// so the click that opens the row from another page does not count.
    let isSelected: Bool
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content
                .contentShape(.rect)
                .simultaneousGesture(TapGesture().onEnded {
                    if isSelected { action() }
                })
        } else {
            content
        }
    }
}

// TEMPORARY diagnosis for macOS 27.0.1, removed together with the fix.
// swiftlint:disable all
@MainActor enum SidebarDiagnosis {
    static var repair = "current"
    static var log: [String] = []
    static func note(_ text: String) { log.append(text) }
    static func button(_ window: NSWindow?) -> String {
        let item = window?.toolbar?.items.first { $0.itemIdentifier.rawValue.hasSuffix("toggleSidebar") }
        return item?.view.map { "\(Int($0.convert($0.bounds, to: nil).minX))" } ?? "-"
    }
    static func state(_ controller: NSSplitViewController?) -> String {
        guard let controller, let item = controller.sidebarItem else { return "no controller" }
        let side = item.viewController.view
        return "laidOut=\(controller.hasLaidOutSidebar) needsLayout=\(controller.splitView.needsLayout)"
            + " allows=\(item.allowsFullHeightLayout) collapsed=\(item.isCollapsed) inWindow=\(controller.splitView.window != nil)"
            + " side=\(side.frame) safeTop=\(side.safeAreaInsets.top)"
            + " superviews=\(sequence(first: side.superview, next: { $0?.superview }).prefix(4).compactMap { $0 }.map { "\(type(of: $0)):\($0.frame)" })"
            + " panes=\(controller.splitView.arrangedSubviews.map(\.frame)) split=\(controller.splitView.frame)"
            + " button=\(button(controller.splitView.window))"
    }
    static func run(_ controller: NSSplitViewController, laidOut: Bool) {
        note("  old view leaves: \(state(controller))")
        guard repair != "none", laidOut || repair.hasPrefix("always") else { return note("  register skipped") }
        let window = controller.splitView.window
        func off() { controller.sidebarItem?.allowsFullHeightLayout = false; controller.splitView.layoutSubtreeIfNeeded(); note("  off: \(state(controller))") }
        func on() { controller.sidebarItem?.allowsFullHeightLayout = true; note("  on: \(state(controller))") }
        DispatchQueue.main.async {
            note("  register runs: \(state(controller))")
            switch repair {
            case "current", "always": off(); on()
            case "windowLayout": off(); on(); window?.contentView?.needsLayout = true; window?.layoutIfNeeded(); note("  window laid out: \(state(controller))")
            case "splitLayout": off(); on(); controller.splitView.needsLayout = true; controller.splitView.layoutSubtreeIfNeeded(); note("  split laid out: \(state(controller))")
            case "windowLayoutOffAndOn":
                off(); window?.layoutIfNeeded(); note("  window laid out off: \(state(controller))")
                on(); controller.splitView.needsLayout = true; window?.layoutIfNeeded(); note("  window laid out on: \(state(controller))")
            case "twoTurns", "alwaysTwoTurns": off(); DispatchQueue.main.async { on() }
            case "late", "alwaysLate": DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { off(); on() }
            case "lateTwoTurns": DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { off(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { on() } }
            case "windowLayoutTwoTurns":
                off(); window?.layoutIfNeeded(); note("  window laid out off: \(state(controller))")
                DispatchQueue.main.async { on(); window?.layoutIfNeeded(); note("  window laid out on: \(state(controller))") }
            case "reinsertView":
                let split = controller.splitView, parent = split.superview, below = parent?.subviews.drop { $0 !== split }.dropFirst().first
                split.removeFromSuperview(); note("  out: \(state(controller))")
                parent?.addSubview(split, positioned: below == nil ? .above : .below, relativeTo: below); note("  in: \(state(controller))")
            case "reinsertItem":
                guard let item = controller.sidebarItem else { return }
                controller.removeSplitViewItem(item); controller.insertSplitViewItem(item, at: 0); note("  item again: \(state(controller))")
            case "fullSizeContent":
                window?.styleMask.remove(.fullSizeContentView); window?.layoutIfNeeded(); note("  style off: \(state(controller))")
                window?.styleMask.insert(.fullSizeContentView); window?.layoutIfNeeded(); note("  style on: \(state(controller))")
            default: note("  unknown repair")
            }
        }
    }
}
// swiftlint:enable all

private extension NSView {
    func sidebarSplitViewController(replacing sidebar: NSSplitViewItem?) -> NSSplitViewController? {
        if let controller = (self as? NSSplitView)?.delegate as? NSSplitViewController, let item = controller.sidebarItem {
            return item === sidebar ? nil : controller
        }
        return subviews.lazy.compactMap { $0.sidebarSplitViewController(replacing: sidebar) }.first
    }
}

private extension NSSplitViewController {
    var sidebarItem: NSSplitViewItem? { splitViewItems.first { $0.behavior == .sidebar } }

    /// The view around the sidebar gets its size in the first layout. `needsLayout` can already be true again after that.
    var hasLaidOutSidebar: Bool { sidebarItem?.viewController.view.superview.map { $0.frame != .zero } ?? false }

    /// A window accepts one full-height sidebar. AppKit ignores a new one for good when its split view is laid out before
    /// the replaced split view has left, which puts the sidebar under the title bar. Turning the full height off
    /// and on makes the split view offer its sidebar once more.
    func registerSidebarAgain() {
        guard let sidebarItem, sidebarItem.allowsFullHeightLayout else { return }
        sidebarItem.allowsFullHeightLayout = false
        splitView.layoutSubtreeIfNeeded()
        sidebarItem.allowsFullHeightLayout = true
    }
}

private struct SidebarCollapseBehavior: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ConfigurationView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ConfigurationView: NSView {
        private weak var sidebar: NSSplitViewItem?

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            guard newWindow == nil, let window else { return }
            // In a normal change the new split view is laid out later, and offering its sidebar twice would delay the page.
            if let replacement = window.contentView?.sidebarSplitViewController(replacing: sidebar) {
                SidebarDiagnosis.run(replacement, laidOut: replacement.hasLaidOutSidebar)
            } else {
                SidebarDiagnosis.note("  old view leaves: no replacement found")
            }
            if window.styleMask.contains(.fullScreen), let sidebar { keep(sidebar, untilFullScreenEndsIn: window) }
        }

        /// A hidden sidebar slides in at the edge of a full screen window. When its split view is replaced meanwhile,
        /// AppKit still messages the sidebar item on leaving full screen, but does not retain it.
        private func keep(_ sidebar: NSSplitViewItem, untilFullScreenEndsIn window: NSWindow) {
            let exits = NotificationCenter.default.notifications(named: NSWindow.didExitFullScreenNotification, object: window)
            Task {
                for await _ in exits.map({ _ in }) { break }
                withExtendedLifetime(sidebar) {}
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            configureSidebar()
        }

        override func layout() {
            super.layout()
            // The native split view can finish attaching its items after this view enters the window.
            configureSidebar()
        }

        private func configureSidebar() {
            guard window != nil else { return }
            var ancestor = superview
            while let view = ancestor {
                if let splitView = view as? NSSplitView,
                   let controller = splitView.delegate as? NSSplitViewController,
                   let sidebar = controller.sidebarItem {
                    self.sidebar = sidebar
                    // The default collapse behavior can grow a narrow window to preserve the detail width.
                    if sidebar.collapseBehavior != .useConstraints {
                        sidebar.collapseBehavior = .useConstraints
                    }
                    return
                }
                ancestor = view.superview
            }
        }
    }
}
#endif
