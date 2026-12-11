#if os(macOS)
import SwiftUI
import YishiCore

struct MacSidebarNavigation<PageContent: View>: View {
    @AppStorage(MacSidebarState.devicePreferenceKey) private var deviceSidebar = MacSidebarState.full
    @SceneStorage("macSidebarWindowState") private var sceneSidebar: String?
    @State private var sidebarReady = false
    @Binding var destination: MacSidebarDestination

    let engine: PomodoroEngine
    let isTimerPresented: Bool
    let onReturnToTimer: () -> Void
    @ViewBuilder let page: () -> PageContent

    init(
        engine: PomodoroEngine,
        destination: Binding<MacSidebarDestination>,
        isTimerPresented: Bool,
        onReturnToTimer: @escaping () -> Void,
        @ViewBuilder page: @escaping () -> PageContent
    ) {
        self.engine = engine
        self._destination = destination
        self.isTimerPresented = isTimerPresented
        self.onReturnToTimer = onReturnToTimer
        self.page = page
    }

    private var sidebar: MacSidebarState {
        MacSidebarState.restored(scene: sceneSidebar, deviceDefault: deviceSidebar)
    }

    private func setSidebar(_ mode: MacSidebarState) {
        guard mode != sidebar else { return }
        sceneSidebar = mode.rawValue
        deviceSidebar = mode
    }

    private var visibility: Binding<NavigationSplitViewVisibility> {
        Binding {
            sidebar.isVisible && !isTimerPresented ? .all : .detailOnly
        } set: { visibility in
            guard sidebarReady, !isTimerPresented,
                  let change = sidebar.visibilityChange(to: visibility != .detailOnly) else { return }
            setSidebar(change)
        }
    }

    private var selection: Binding<MacSidebarDestination?> {
        Binding {
            destination.queueID == nil ? destination : .queueOverview
        } set: { selection in
            if let selection {
                destination = selection
            }
        }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: visibility) {
            sidebarContent
                .toolbar(removing: .sidebarToggle)
                .toolbar {
                    if sidebar == .full {
                        ToolbarItem(placement: .automatic) {
                            sidebarToggle
                        }
                    }
                }
                .id(sidebar.usesRail)
                .navigationSplitViewColumnWidth(
                    min: sidebarWidth, ideal: sidebarWidth, max: sidebar.usesRail ? sidebarWidth : 340
                )
        } detail: {
            page()
                .toolbar {
                    if sidebar != .full && !isTimerPresented {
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
                    if !isTimerPresented && engine.activeSession != nil {
                        ToolbarItem(placement: .automatic) {
                            MiniTimerBar(engine: engine, onOpen: onReturnToTimer)
                                .glassEffect(.regular, in: Capsule())
                        }
                    }
                }
        }
        .task {
            if sceneSidebar == nil { sceneSidebar = deviceSidebar.rawValue }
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
            visibility.wrappedValue = sidebar.isVisible ? .detailOnly : .all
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
            List(selection: selection) {
                ForEach(YishiTab.allCases) { tab in
                    pageRow(tab, summary: summary)
                        .tag(tab.sidebarDestination)
                }
            }
            .listStyle(.sidebar)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                withAnimation {
                    setSidebar(sidebar.togglingRail())
                }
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
    }

    private func pageRow(_ tab: YishiTab, summary: WeeklyQueueBudgetSummary) -> some View {
        let badge = tab == .tasks ? engine.sidebarPlanningBadge : summary.sidebarBudgetText
        return Group {
            if sidebar.usesRail {
                Label(tab.title, systemImage: tab.systemImage)
                    .labelStyle(.iconOnly)
                    .font(.system(size: 16))
                    .frame(maxWidth: .infinity, minHeight: 24)
            } else {
                HStack {
                    Label(tab.title, systemImage: tab.systemImage)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text(badge)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.title)
        .accessibilityValue(sidebar.usesRail ? "" : badge)
        .help(tab.title)
    }
}
#endif
