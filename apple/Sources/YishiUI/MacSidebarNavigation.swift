#if os(macOS)
import SwiftUI
import YishiCore

struct MacSidebarNavigation<PageContent: View>: View {
    private static var tickAnchor: Date { Date(timeIntervalSinceReferenceDate: 0) }

    @AppStorage(MacSidebarState.devicePreferenceKey) private var deviceSidebar = MacSidebarState.full
    @SceneStorage("macSidebarWindowState") private var sceneSidebar: String?
    @State private var sidebarReady = false
    @Binding var destination: MacSidebarDestination
    @State private var showingNewTask = false

    let engine: PomodoroEngine
    @ViewBuilder let page: () -> PageContent

    init(
        engine: PomodoroEngine,
        destination: Binding<MacSidebarDestination>,
        @ViewBuilder page: @escaping () -> PageContent
    ) {
        self.engine = engine
        self._destination = destination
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
            sidebar.isVisible ? .all : .detailOnly
        } set: { visibility in
            guard sidebarReady,
                  let change = sidebar.visibilityChange(to: visibility != .detailOnly) else { return }
            setSidebar(change)
        }
    }

    private var selection: Binding<MacSidebarDestination?> {
        Binding {
            destination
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
            detailContent
                .toolbar {
                    if sidebar != .full {
                        ToolbarItem(placement: .navigation) {
                            sidebarToggle
                        }
                    }
                    if destination == .focus {
                        ToolbarItem(placement: .primaryAction) {
                            Button {
                                showingNewTask = true
                            } label: {
                                Image(systemName: "plus")
                            }
                            .accessibilityLabel(String(localized: "New Task", bundle: .module))
                        }
                    }
                    if engine.sidebarFocusBadge().showsCapsule(sidebar: sidebar, isOnFocus: destination == .focus) {
                        ToolbarItem(placement: .automatic) {
                            timerCapsule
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
        .sheet(isPresented: $showingNewTask) {
            NewTaskSheet(engine: engine) { id in
                engine.inspectPlanningTask(id)
                destination = .planning
            }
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

    @ViewBuilder
    private var detailContent: some View {
        if let selectedQueueID = destination.queueID {
            QueueDetailSheet(engine: engine, queueID: selectedQueueID, embedded: true) {
                destination = .focus
            }
            .id(selectedQueueID)
        } else if destination == .focus {
            page()
                .navigationTitle(YishiTab.focus.title)
        } else {
            page()
        }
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
                if !queues.isEmpty {
                    Section {
                        ForEach(BudgetedQueueEngine.sections(from: queues).flatMap(\.evaluations)) { evaluation in
                            queueRow(evaluation)
                                .tag(MacSidebarDestination.queue(evaluation.id))
                        }
                    } header: {
                        if rail {
                            VStack {
                                Divider()
                            }
                            .frame(width: 26)
                            .frame(maxWidth: .infinity)
                        } else {
                            Text("Queues", bundle: .module)
                        }
                    }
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

    @ViewBuilder
    private func pageRow(_ tab: YishiTab, summary: WeeklyQueueBudgetSummary) -> some View {
        if tab == .focus {
            TimelineView(.periodic(from: Self.tickAnchor, by: 1)) { _ in
                let badge = engine.sidebarFocusBadge()
                pageLabel(tab, badge: badge.text, isLive: badge.isLive)
            }
        } else {
            let badge = tab == .tasks ? engine.sidebarPlanningBadge : summary.sidebarBudgetText
            pageLabel(tab, badge: badge, isLive: false)
        }
    }

    private func pageLabel(_ tab: YishiTab, badge: String, isLive: Bool) -> some View {
        Group {
            if sidebar.usesRail {
                VStack(spacing: 3) {
                    Label(tab.title, systemImage: tab.systemImage)
                        .labelStyle(.iconOnly)
                        .font(.system(size: 16))
                    if isLive {
                        badgeText(badge, isLive: true)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 24)
            } else {
                HStack {
                    Label(tab.title, systemImage: tab.systemImage)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    badgeText(badge, isLive: isLive)
                        .fixedSize()
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.title)
        .accessibilityValue(sidebar.usesRail && !isLive ? "" : badge)
        .help(tab.title)
    }

    private func badgeText(_ text: String, isLive: Bool) -> some View {
        Text(text)
            .font(.caption.monospacedDigit())
            .foregroundStyle(isLive ? YishiPalette.focus : .secondary)
            .lineLimit(1)
    }

    private func queueRow(_ evaluation: BudgetedQueueEvaluation) -> some View {
        let queue = evaluation.queue
        let accent = YishiPalette.queueAccent(for: queue.accent)
        let progressColor = evaluation.isBudgetMet ? YishiPalette.quadrantQ2Accent : accent
        let budgetText = evaluation.sidebarBudgetText
        let status = evaluation.isBudgetMet ? String(localized: "\(budgetText) · Target met", bundle: .module) : budgetText

        return Group {
            if sidebar.usesRail {
                Gauge(value: evaluation.cycleProgress) {
                    Text(queue.name)
                } currentValueLabel: {
                    Image(systemName: "circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(progressColor)
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(progressColor)
                // The capacity style has a fixed intrinsic size on macOS, even at .mini.
                .scaleEffect(0.38)
                .frame(width: 22, height: 22)
                .frame(maxWidth: .infinity, minHeight: 24)
            } else {
                HStack(spacing: 8) {
                    Circle().fill(accent)
                        .frame(width: 8, height: 8)
                        .frame(width: 16)
                    Text(queue.name)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if evaluation.isBudgetMet {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(YishiPalette.quadrantQ2Accent)
                    } else {
                        badgeText(budgetText, isLive: false)
                            .fixedSize()
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(queue.name)
        .accessibilityValue(status)
        .help(String(localized: "\(queue.name) · \(status)", bundle: .module))
    }

    private var timerCapsule: some View {
        TimelineView(.periodic(from: Self.tickAnchor, by: 1)) { _ in
            let badge = engine.sidebarFocusBadge()
            if badge.showsCapsule(sidebar: sidebar, isOnFocus: destination == .focus), let title = badge.taskTitle {
                SidebarTimerCapsule(time: badge.text, title: title) {
                    destination = .focus
                }
            }
        }
    }
}

private struct SidebarTimerCapsule: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let time: String
    let title: String
    let onReturn: () -> Void

    var body: some View {
        Button(action: onReturn) {
            HStack(spacing: 7) {
                Image(systemName: "circle.fill")
                    .font(.system(size: 7))
                    .foregroundStyle(YishiPalette.focus)
                    .frame(width: 9, height: 9)
                    .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                    .accessibilityHidden(true)
                Text(time)
                    .monospacedDigit()
                    .foregroundStyle(YishiPalette.focus)
                Text(title)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 150, alignment: .leading)
            }
            .font(.callout)
        }
        .buttonBorderShape(.capsule)
        .help(String(localized: "Return to Focus", bundle: .module))
        .accessibilityLabel(String(localized: "Return to Focus", bundle: .module))
        .accessibilityValue(String(localized: "\(title) · \(time)", bundle: .module))
    }
}
#endif
