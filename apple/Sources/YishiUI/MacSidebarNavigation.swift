#if os(macOS)
import SwiftUI
import YishiCore

struct MacSidebarNavigation<PageContent: View>: View {
    private static var tickAnchor: Date { Date(timeIntervalSinceReferenceDate: 0) }

    @AppStorage("macSidebarState") private var sidebar = MacSidebarState.full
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

    private var visibility: Binding<NavigationSplitViewVisibility> {
        Binding {
            sidebar.isVisible ? .all : .detailOnly
        } set: { visibility in
            sidebar = sidebar.settingVisible(visibility != .detailOnly)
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
        } detail: {
            detailContent
                .toolbar {
                    if destination == .focus {
                        ToolbarItem(placement: .primaryAction) {
                            Button {
                                showingNewTask = true
                            } label: {
                                Image(systemName: "plus")
                            }
                            .accessibilityLabel("新建任务")
                        }
                    }
                    if engine.sidebarFocusBadge().showsCapsule(sidebar: sidebar, isOnFocus: destination == .focus) {
                        ToolbarItem(placement: .automatic) {
                            timerCapsule
                        }
                    }
                }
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

    private var sidebarContent: some View {
        let rail = sidebar.usesRail
        // Leave room for the traffic lights and the native sidebar toolbar item.
        let width: CGFloat = rail ? 154 : 218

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
                        ForEach(queues) { evaluation in
                            queueRow(evaluation)
                                .tag(MacSidebarDestination.queue(evaluation.id))
                        }
                    } header: {
                        if rail {
                            Rectangle()
                                .fill(.quaternary)
                                .frame(width: 26, height: 1)
                                .frame(maxWidth: .infinity)
                        } else {
                            Text("队列")
                        }
                    }
                }
            }
            .listStyle(.sidebar)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                withAnimation {
                    sidebar = sidebar.togglingRail()
                }
            } label: {
                Image(systemName: rail ? "chevron.right.2" : "chevron.left.2")
                    .frame(width: 32, height: 28)
            }
            .buttonStyle(.borderless)
            .help(rail ? "展开边栏" : "最小化边栏")
            .accessibilityLabel(rail ? "展开边栏" : "最小化边栏")
            .frame(maxWidth: .infinity, alignment: rail ? .center : .leading)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        // Recreate only the sidebar when its fixed column width changes.
        .id(rail)
        .frame(width: width)
        .navigationSplitViewColumnWidth(min: width, ideal: width, max: width)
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
                    if isLive {
                        badgeText(badge, isLive: true)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 24)
            } else {
                HStack {
                    Label(tab.title, systemImage: tab.systemImage)
                    Spacer(minLength: 4)
                    badgeText(badge, isLive: isLive)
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
        let status = evaluation.isBudgetMet ? "\(budgetText) · 已达标" : budgetText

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
                .scaleEffect(0.38)
                .frame(width: 20, height: 20)
                .frame(maxWidth: .infinity, minHeight: 24)
            } else {
                HStack(spacing: 8) {
                    Circle().fill(accent)
                        .overlay {
                            if destination.queueID == queue.id {
                                Circle().strokeBorder(.background.opacity(0.8), lineWidth: 1)
                            }
                        }
                        .frame(width: 8, height: 8)
                        .frame(width: 16)
                    Text(queue.name)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if evaluation.isBudgetMet {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(YishiPalette.quadrantQ2Accent)
                    } else {
                        badgeText(budgetText, isLive: false)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(queue.name)
        .accessibilityValue(status)
        .help("\(queue.name) · \(status)")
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
    @State private var dimmed = false

    let time: String
    let title: String
    let onReturn: () -> Void

    var body: some View {
        Button(action: onReturn) {
            HStack(spacing: 7) {
                Circle()
                    .fill(YishiPalette.focus)
                    .frame(width: 7, height: 7)
                    .opacity(dimmed ? 0.45 : 1)
                    .onAppear {
                        guard !reduceMotion else { return }
                        withAnimation(.easeInOut(duration: 1.2).repeatForever()) {
                            dimmed = true
                        }
                    }
                Text(time)
                    .monospacedDigit()
                    .foregroundStyle(YishiPalette.focus)
                Text(title)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .font(.callout)
        }
        .buttonBorderShape(.capsule)
        .help("回到专注")
        .accessibilityLabel("回到专注")
        .accessibilityValue("\(title) · \(time)")
    }
}
#endif
