import SwiftUI
import YishiCore

/// Full queue list & budget settings sheet presented from Queue cards and Planning soft candidates.
public struct QueueDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Bindable private var engine: PomodoroEngine
    private let queueID: UUID
    private let overrideNow: Date?
    private let onLaunchFocus: ((TimerTarget) -> Void)?
    private let embedded: Bool

    @FocusState private var isQuickAddFocused: Bool

    @State private var quickAddTitle: String = ""
    @State private var isCompletedExpanded: Bool = false
    @State private var showingDeleteConfirm: Bool = false
    @State private var showingSettings = false

    public init(
        engine: PomodoroEngine,
        queueID: UUID,
        overrideNow: Date? = nil,
        onLaunchFocus: ((TimerTarget) -> Void)? = nil
    ) {
        self.init(engine: engine, queueID: queueID, overrideNow: overrideNow, embedded: false,
                  onLaunchFocus: onLaunchFocus)
    }

    init(
        engine: PomodoroEngine,
        queueID: UUID,
        overrideNow: Date? = nil,
        embedded: Bool,
        onLaunchFocus: ((TimerTarget) -> Void)?
    ) {
        self.engine = engine
        self.queueID = queueID
        self.overrideNow = overrideNow
        self.embedded = embedded
        self.onLaunchFocus = onLaunchFocus
    }

    private var currentQueue: BudgetedQueue? {
        engine.queues.first(where: { $0.id == queueID })
    }

    public var body: some View {
        if embedded {
            detail
        } else {
            NavigationStack {
                detail
            }
            #if os(macOS)
            .frame(minWidth: 460, idealWidth: 520, minHeight: 500)
            #endif
        }
    }

    private var detail: some View {
        Group {
            if let queue = currentQueue,
               let evaluation = engine.queueEvaluation(for: queueID, at: overrideNow ?? engine.currentDate) {
                detailList(queue: queue, evaluation: evaluation)
            } else {
                ContentUnavailableView(String(
                    localized: "Queue Removed",
                    bundle: .module
                ), systemImage: "line.3.horizontal.decrease")
            }
        }
        .navigationTitle(currentQueue?.name ?? String(localized: "Queue Details", bundle: .module))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if !embedded {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Done", bundle: .module)) {
                        dismiss()
                    }
                }
            }
            if let queue = currentQueue {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if embedded {
                            Button {
                                showingSettings = true
                            } label: {
                                Label(String(localized: "Queue Settings", bundle: .module), systemImage: "gearshape")
                            }
                        }
                        if queue.headItem != nil {
                            Button {
                                launchFocus()
                            } label: {
                                Label(String(localized: "Focus on First Item", bundle: .module), systemImage: "play.fill")
                            }
                        }

                        if !embedded && engine.activeSession?.queueID != queue.id {
                            Divider()
                            Button(role: .destructive) {
                                showingDeleteConfirm = true
                            } label: {
                                Label(String(localized: "Delete Queue", bundle: .module), systemImage: "trash")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel(String(localized: "Queue Actions", bundle: .module))
                }
                if embedded {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            isQuickAddFocused = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel(String(localized: "Add to Queue", bundle: .module))
                    }
                }
            }
        }
        .sheet(isPresented: $showingSettings) {
            QueueBudgetSettingsView(engine: engine, queueID: queueID)
        }
        .confirmationDialog(
            String(localized: "Delete this queue?", bundle: .module),
            isPresented: $showingDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button(String(localized: "Delete Queue", bundle: .module), role: .destructive) {
                engine.deleteQueue(queueID)
                dismiss()
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        }
    }

    private func launchFocus() {
        guard let item = currentQueue?.headItem else { return }
        onLaunchFocus?(.queueItem(queueID: queueID, itemID: item.id))
        if !embedded { dismiss() }
    }

    private func detailList(queue: BudgetedQueue, evaluation: BudgetedQueueEvaluation) -> some View {
        let openItems = queue.openItems
        let completedItems = queue.completedItems

        return List {
            if embedded {
                Section {
                    budgetProgress(queue: queue, evaluation: evaluation)
                }
                if let head = openItems.first {
                    Section(String(localized: "Up Next", bundle: .module)) {
                        openItemRow(queue: queue, item: head, index: 0, totalCount: openItems.count)
                    }
                } else {
                    Section {
                        emptyQueueHint
                    }
                }
                if openItems.count > 1 {
                    backlogSection(queue: queue, openItems: openItems)
                }
            } else {
                budgetSettingsSection(queue: queue, evaluation: evaluation)
                quickAddSection(queue: queue)
                openItemsSection(queue: queue, openItems: openItems)
            }
            if !completedItems.isEmpty {
                completedItemsSection(queue: queue, completedItems: completedItems)
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if embedded {
                quickAddField(queue: queue)
                    .padding(12)
                    .background(.bar)
            }
        }
    }

    private func budgetSettingsSection(
        queue: BudgetedQueue,
        evaluation: BudgetedQueueEvaluation
    ) -> some View {
        Section {
            budgetProgress(queue: queue, evaluation: evaluation)
            QueueBudgetControls(engine: engine, queue: queue)
        } footer: {
            QueueBudgetFooter(cadence: queue.cadence)
        }
    }

    private func budgetProgress(queue: BudgetedQueue, evaluation: BudgetedQueueEvaluation) -> some View {
        let accentColor = YishiPalette.queueAccent(for: queue.accent)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(queue.cadence.isDaily
                    ? String(localized: "Today’s Budget Progress", bundle: .module)
                    : String(localized: "Weekly Budget Progress", bundle: .module))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(QueueFormatting.cycleStatText(for: evaluation))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(evaluation.isBudgetMet ? YishiPalette.quadrantQ2Accent : .primary)
            }

            QueueProgressBar(
                progress: evaluation.cycleProgress,
                fillColor: evaluation.isBudgetMet ? YishiPalette.quadrantQ2Accent : accentColor,
                height: 5
            )

            if let rollup = QueueFormatting.dailyWeeklyRollupText(for: evaluation) {
                Text(rollup)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func backlogSection(queue: BudgetedQueue, openItems: [QueueItem]) -> some View {
        Section {
            ForEach(Array(openItems.enumerated().dropFirst()), id: \.element.id) { index, item in
                openItemRow(queue: queue, item: item, index: index, totalCount: openItems.count)
            }
            .onMove { source, destination in
                let queueOffsets = IndexSet(source.map { $0 + 1 })
                engine.moveOpenQueueItems(in: queue.id, fromOffsets: queueOffsets, toOffset: destination + 1)
            }
        } header: {
            Text("Backlog · \(openItems.count - 1)", bundle: .module)
                .monospacedDigit()
        }
    }

    private func quickAddSection(queue: BudgetedQueue) -> some View {
        Section {
            quickAddField(queue: queue)
        }
    }

    private func quickAddField(queue: BudgetedQueue) -> some View {
        HStack(spacing: 8) {
            TextField(String(localized: "Item title", bundle: .module), text: $quickAddTitle)
                .focused($isQuickAddFocused)
                .submitLabel(.done)
                .onSubmit {
                    submitQuickAdd(to: queue.id)
                }
            Button {
                submitQuickAdd(to: queue.id)
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .tint(YishiPalette.focus)
            .disabled(quickAddTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel(String(localized: "Add to Queue", bundle: .module))
        }
    }

    private var emptyQueueHint: some View {
        Text(embedded
            ? String(localized: "Enter a title to add the first item.", bundle: .module)
            : String(localized: "Enter a title above to add the first item.", bundle: .module))
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func openItemsSection(queue: BudgetedQueue, openItems: [QueueItem]) -> some View {
        Section {
            if openItems.isEmpty {
                emptyQueueHint
            } else {
                ForEach(Array(openItems.enumerated()), id: \.element.id) { index, item in
                    openItemRow(queue: queue, item: item, index: index, totalCount: openItems.count)
                }
                .onMove { source, destination in
                    engine.moveOpenQueueItems(in: queue.id, fromOffsets: source, toOffset: destination)
                }
                .onDelete { offsets in
                    for offset in offsets where offset < openItems.count {
                        engine.deleteQueueItem(openItems[offset].id, in: queue.id)
                    }
                }
            }
        } header: {
            HStack {
                Text("Pending · \(openItems.count)", bundle: .module)
                    .monospacedDigit()
                Spacer()
                if openItems.count > 1 {
                    Text("Touch and hold to reorder", bundle: .module)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }
}

private extension QueueDetailSheet {
    private func openItemRow(
        queue: BudgetedQueue,
        item: QueueItem,
        index: Int,
        totalCount: Int
    ) -> some View {
        let isHead = index == 0

        return HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    _ = engine.completeQueueItem(item.id, in: queue.id)
                }
            } label: {
                Image(systemName: "circle")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .buttonBorderShape(.circle)
            .accessibilityLabel(String(localized: "Complete \(item.title)", bundle: .module))

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if !embedded {
                        Text(isHead
                            ? String(localized: "Up Next", bundle: .module)
                            : String(localized: "#\(index + 1)", bundle: .module))
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(isHead ? YishiPalette.focus : .secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(
                                isHead ? YishiPalette.focusTrack : YishiPalette.subtleFill,
                                in: Capsule()
                            )
                    }

                    Text(item.title)
                        .font(.subheadline.weight(isHead ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(QueueFormatting.itemSpentLabel(for: item))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isHead {
                Button {
                    launchFocus()
                } label: {
                    Image(systemName: "play.fill")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .accessibilityLabel(String(localized: "Start focusing on \(item.title)", bundle: .module))
            }
        }
        .padding(.vertical, 2)
        .contextMenu {
            itemContextMenu(queue: queue, item: item, index: index, totalCount: totalCount)
        }
    }

    @ViewBuilder
    private func itemContextMenu(
        queue: BudgetedQueue,
        item: QueueItem,
        index: Int,
        totalCount: Int
    ) -> some View {
        if index > 0 {
            Button {
                engine.moveOpenQueueItem(in: queue.id, itemID: item.id, by: -1)
            } label: {
                Label(String(localized: "Move Up", bundle: .module), systemImage: "arrow.up")
            }
        }
        if index < totalCount - 1 {
            Button {
                engine.moveOpenQueueItem(in: queue.id, itemID: item.id, by: 1)
            } label: {
                Label(String(localized: "Move Down", bundle: .module), systemImage: "arrow.down")
            }
        }
        Button {
            _ = engine.completeQueueItem(item.id, in: queue.id)
        } label: {
            Label(String(localized: "Mark Complete", bundle: .module), systemImage: "checkmark.circle")
        }
        if engine.activeSession?.queueItemID != item.id {
            Divider()
            Button(role: .destructive) {
                engine.deleteQueueItem(item.id, in: queue.id)
            } label: {
                Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
            }
        }
    }

    private func completedItemsSection(
        queue: BudgetedQueue,
        completedItems: [QueueItem]
    ) -> some View {
        Section {
            DisclosureGroup(isExpanded: $isCompletedExpanded) {
                ForEach(completedItems) { item in
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                _ = engine.restoreQueueItem(item.id, in: queue.id)
                            }
                        } label: {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.body)
                                .foregroundStyle(YishiPalette.quadrantQ2Accent)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "Restore \(item.title)", bundle: .module))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.subheadline)
                                .strikethrough(true, color: .secondary)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text(QueueFormatting.itemSpentLabel(for: item))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 2)
                }
            } label: {
                Text("Completed · \(completedItems.count)", bundle: .module)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func submitQuickAdd(to queueID: UUID) {
        guard engine.appendQueueItem(to: queueID, title: quickAddTitle) != nil else { return }
        quickAddTitle = ""
    }
}
