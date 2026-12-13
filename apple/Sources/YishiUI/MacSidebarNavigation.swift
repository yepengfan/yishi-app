#if os(macOS)
import AppKit
import SwiftUI
import YishiCore

enum MacWindowLayout {
    static let planningMinimumWidth: CGFloat = 550
    static let inspectorMinimumWidth: CGFloat = 310
    static let inspectorMaximumWidth: CGFloat = 420
    static let minimumWidth: CGFloat = 780
    static let inspectorWindowMinimumWidth = planningMinimumWidth + inspectorMinimumWidth + 2
}

extension EnvironmentValues {
    @Entry var taskInspectorMaxWidth: CGFloat = MacWindowLayout.inspectorMaximumWidth
    @Entry public var restoresMacSidebarScene: Bool = true
}

struct MacSidebarNavigation<PageContent: View>: View {
    @Environment(\.restoresMacSidebarScene) private var restoresMacSidebarScene
    @AppStorage(MacSidebarState.devicePreferenceKey) private var deviceSidebar = MacSidebarState.full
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
    let onReturnToTimer: () -> Void
    @ViewBuilder let page: () -> PageContent

    init(
        engine: PomodoroEngine,
        destination: Binding<MacSidebarDestination>,
        isTimerPresented: Bool,
        isTaskInspectorPresented: Bool,
        onReturnToTimer: @escaping () -> Void,
        @ViewBuilder page: @escaping () -> PageContent
    ) {
        self.engine = engine
        self._destination = destination
        self.isTimerPresented = isTimerPresented
        self.isTaskInspectorPresented = isTaskInspectorPresented
        self.onReturnToTimer = onReturnToTimer
        self.page = page
    }

    private var sidebar: MacSidebarState {
        MacSidebarState.restored(scene: restoresMacSidebarScene ? sceneSidebar : nil, deviceDefault: deviceSidebar)
    }

    private func setSidebar(_ mode: MacSidebarState) {
        guard mode != sidebar else { return }
        if restoresMacSidebarScene { sceneSidebar = mode.rawValue }
        deviceSidebar = mode
    }

    private var sidebarFootprint: CGFloat { max(sidebarWidth, visibleSidebarWidth) + 1 }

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
            sidebar.isVisible && !isTimerPresented && !inspectorHidesSidebar ? .all : .detailOnly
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
                .toolbar(removing: .sidebarToggle)
                .toolbar {
                    if sidebar == .full && !inspectorHidesSidebar {
                        ToolbarItem(placement: .automatic) {
                            sidebarToggle
                        }
                    }
                }
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { width in
                    if width > 0 { visibleSidebarWidth = width }
                })
                .id(sidebar.usesRail)
                .navigationSplitViewColumnWidth(
                    min: sidebarWidth, ideal: sidebarWidth, max: sidebar.usesRail ? sidebarWidth : 340
                )
        } detail: {
            page()
                .background {
                    SidebarCollapseBehavior()
                        .id(sidebar.usesRail)
                        .allowsHitTesting(false)
                }
                .environment(\.taskInspectorMaxWidth, inspectorMaxWidth)
                .navigationSplitViewColumnWidth(
                    min: MacWindowLayout.planningMinimumWidth, ideal: 620
                )
                .toolbar {
                    if sidebar != .full && !isTimerPresented && !inspectorHidesSidebar {
                        ToolbarItem(placement: .navigation) {
                            sidebarToggle
                        }
                    }
                    if !isTimerPresented && destination.queueID != nil {
                        ToolbarItem(placement: .navigation) {
                            Button(YishiTab.queue.title, systemImage: "chevron.backward") {
                                destination = .queueOverview
                            }
                        }
                    }
                    if !isTimerPresented && engine.presentedTimerTarget != nil {
                        ToolbarItem(placement: .automatic) {
                            MiniTimerBar(engine: engine, onOpen: onReturnToTimer)
                                .glassEffect(.regular, in: Capsule())
                        }
                    }
                }
        }
        // The timer's detail-only split must not restore its collapsed column into Tasks.
        .id(isTimerPresented)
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
            if restoresMacSidebarScene, sceneSidebar == nil { sceneSidebar = deviceSidebar.rawValue }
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

    private var sidebarToggle: some View {
        let title: String = sidebar.isVisible
            ? String(localized: "Hide Sidebar", bundle: .module)
            : String(localized: "Show Sidebar", bundle: .module)
        return Button {
            inspectorCollapsedSidebar = false
            setSidebar(sidebar.settingVisible(!sidebar.isVisible))
        } label: {
            Label(title, systemImage: "sidebar.leading")
                .labelStyle(.iconOnly)
        }
        .accessibilityLabel(Text(title))
        .help(Text(title))
    }

    private var sidebarWidth: CGFloat {
        sidebar.usesRail ? 88 : 218
    }

    private var sidebarContent: some View {
        let rail = sidebar.usesRail

        return TimelineView(.everyMinute) { context in
            let queues = engine.queueEvaluations(at: context.date)
            let summary = BudgetedQueueEngine.weeklySummary(from: queues)
            GeometryReader { space in
                let viewport = space.frame(in: .global)
                let viewportHeight = viewport.height
                let spacing = max(0, viewportHeight - (settingsBottomWithoutSpacing ?? viewportHeight) - 16)
                List(selection: selection) {
                    ForEach([YishiTab.tasks, .queue]) { tab in
                        sidebarRow(tab, summary: summary)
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
            .onChange(of: rail) { _, _ in settingsBottomWithoutSpacing = nil }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            railToggle(rail: rail)
        }
    }

    private func sidebarRow(_ tab: YishiTab, summary: WeeklyQueueBudgetSummary?) -> some View {
        pageRow(tab, summary: summary)
            .accessibilityIdentifier("sidebar-\(tab.rawValue)")
    }

    private func railToggle(rail: Bool) -> some View {
        Button {
            withAnimation { setSidebar(sidebar.togglingRail()) }
        } label: {
            Image(systemName: rail ? "chevron.forward.2" : "chevron.backward.2")
                .frame(width: 32, height: 28)
        }
        .buttonStyle(.borderless)
        .tint(.secondary)
        .help(rail
            ? String(localized: "Expand Sidebar", bundle: .module)
            : String(localized: "Minimize Sidebar", bundle: .module))
        .accessibilityLabel(rail
            ? String(localized: "Expand Sidebar", bundle: .module)
            : String(localized: "Minimize Sidebar", bundle: .module))
        .frame(maxWidth: .infinity, alignment: rail ? .center : .trailing)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private func pageRow(_ tab: YishiTab, summary: WeeklyQueueBudgetSummary?) -> some View {
        let badge = tab == .tasks ? engine.sidebarPlanningBadge : summary?.sidebarBudgetText
        let symbol = tab == .settings ? "gearshape" : tab.systemImage
        return Group {
            if sidebar.usesRail {
                Label(tab.title, systemImage: symbol)
                    .labelStyle(.iconOnly)
                    .font(.system(size: 16))
                    .frame(maxWidth: .infinity, minHeight: 24)
            } else {
                HStack {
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
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.title)
        .accessibilityValue(sidebar.usesRail ? "" : badge ?? "")
        .help(tab.title)
    }
}

private struct SidebarCollapseBehavior: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ConfigurationView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ConfigurationView: NSView {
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
                   let sidebar = controller.splitViewItems.first(where: { $0.behavior == .sidebar }) {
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
