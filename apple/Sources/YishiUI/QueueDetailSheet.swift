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
    @State private var editingItem: QueueItemSelection?
    #if os(macOS)
    @State private var selectedItemID: UUID?
    #endif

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
        .sheet(item: $editingItem) { selection in
            QueueItemEditor(engine: engine, selection: selection, embedded: false) {
                editingItem = nil
            }
            #if os(macOS)
            .frame(minWidth: 380, minHeight: 240)
            #endif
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

    private func launchFocus(on item: QueueItem? = nil) {
        guard let item = item ?? currentQueue?.headItem else { return }
        onLaunchFocus?(.queueItem(queueID: queueID, itemID: item.id))
        if !embedded { dismiss() }
    }

    private func detailList(queue: BudgetedQueue, evaluation: BudgetedQueueEvaluation) -> some View {
        let completedItems = queue.completedItems

        return List(selection: itemSelection) {
            if embedded {
                Section {
                    budgetProgress(queue: queue, evaluation: evaluation)
                }
            } else {
                budgetSettingsSection(queue: queue, evaluation: evaluation)
                quickAddSection(queue: queue)
            }
            openItemsSection(queue: queue, openItems: queue.openItems)
            if !completedItems.isEmpty {
                completedItemsSection(queue: queue, completedItems: completedItems)
            }
        }
        .accessibilityIdentifier("queue-detail-list")
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        .onKeyPress(.return) {
            guard let item = selectedOpenItem else { return .ignored }
            openEditor(for: item)
            return .handled
        }
        .onDeleteCommand {
            guard let item = selectedOpenItem, canDelete(item) else { return }
            delete(item)
            selectedItemID = nil
        }
        #endif
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                UndoPill(engine: engine, page: .queues, overrideNow: overrideNow)
                if embedded {
                    quickAddField(queue: queue)
                        .padding(12)
                        .background(.bar)
                }
            }
        }
    }

    private var itemSelection: Binding<UUID?>? {
        #if os(macOS)
        $selectedItemID
        #else
        nil
        #endif
    }

    #if os(macOS)
    private var selectedOpenItem: QueueItem? {
        guard !isQuickAddFocused, editingItem == nil else { return nil }
        return currentQueue?.openItems.first { $0.id == selectedItemID }
    }
    #endif

    private func budgetSettingsSection(
        queue: BudgetedQueue,
        evaluation: BudgetedQueueEvaluation
    ) -> some View {
        Section {
            budgetProgress(queue: queue, evaluation: evaluation)
            QueueBudgetControls(engine: engine, queue: queue)
        } footer: {
            QueueBudgetFooter(cadence: queue.cadence, hasBudget: queue.hasBudget)
        }
    }

    @ViewBuilder
    private func budgetProgress(queue: BudgetedQueue, evaluation: BudgetedQueueEvaluation) -> some View {
        if queue.hasBudget {
            budgetedProgress(queue: queue, evaluation: evaluation)
        } else {
            Text(QueueFormatting.cycleStatText(for: evaluation))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("queue-detail-weekly-focus")
        }
    }

    private func budgetedProgress(queue: BudgetedQueue, evaluation: BudgetedQueueEvaluation) -> some View {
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
        .accessibilityIdentifier("queue-detail-budget-progress")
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
                    openItemRow(queue: queue, item: item, index: index)
                        .tag(item.id)
                }
                .onMove { source, destination in
                    engine.moveOpenQueueItems(in: queue.id, fromOffsets: source, toOffset: destination)
                }
            }
        } header: {
            Text("Pending · \(openItems.count)", bundle: .module)
                .monospacedDigit()
        }
    }
}

private extension QueueDetailSheet {
    private func openItemRow(
        queue: BudgetedQueue,
        item: QueueItem,
        index: Int
    ) -> some View {
        let isHead = index == 0
        let target = TimerTarget.queueItem(queueID: queue.id, itemID: item.id)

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

            openItemDetails(item, index: index)

            if engine.presentedTimerTarget == target {
                TimerRowButton(
                    engine: engine, target: target, title: item.title, identifier: "queue-item-timer-\(item.id)",
                    onOpen: { launchFocus(on: item) }
                )
            } else if isHead {
                RowPlayButton(label: Text("Start focusing on \(item.title)", bundle: .module)) {
                    launchFocus()
                }
            }
        }
        .padding(.vertical, 2)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if canDelete(item) {
                Button(role: .destructive) {
                    delete(item)
                } label: {
                    Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
                }
            }
        }
    }

    @ViewBuilder
    private func openItemDetails(_ item: QueueItem, index: Int) -> some View {
        #if os(iOS)
        let target = TimerTarget.queueItem(queueID: queueID, itemID: item.id)
        if engine.presentedTimerTarget == target {
            // The active row has no swipe action. Require a tap to open its editor.
            openItemLabel(item, index: index)
                .onTapGesture { openEditor(for: item) }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { openEditor(for: item) }
                .accessibilityIdentifier("queue-item-details-\(item.id)")
        } else {
            Button {
                openEditor(for: item)
            } label: {
                openItemLabel(item, index: index)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("queue-item-details-\(item.id)")
        }
        #else
        openItemLabel(item, index: index)
            .simultaneousGesture(TapGesture(count: 2).onEnded { openEditor(for: item) })
            .accessibilityElement(children: .combine)
            .accessibilityAction { openEditor(for: item) }
            .accessibilityIdentifier("queue-item-details-\(item.id)")
        #endif
    }

    private func openItemLabel(_ item: QueueItem, index: Int) -> some View {
        let isHead = index == 0
        let isSelected = itemSelection?.wrappedValue == item.id
        let badgeColor: Color = if isSelected {
            .primary
        } else {
            isHead ? YishiPalette.focus : .secondary
        }

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if isHead && engine.presentedTimerTarget == .queueItem(queueID: queueID, itemID: item.id) {
                        InProgressMark(engine: engine, now: engine.currentDate)
                    } else {
                        Text(isHead
                            ? String(localized: "Up Next", bundle: .module)
                            : String(localized: "#\(index + 1)", bundle: .module))
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(badgeColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(
                                isHead && !isSelected ? YishiPalette.focusTrack : YishiPalette.subtleFill,
                                in: Capsule()
                            )
                    }

                    Text(item.title)
                        .font(.subheadline.weight(isHead ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !isHead && engine.presentedTimerTarget == .queueItem(queueID: queueID, itemID: item.id) {
                    InProgressMark(engine: engine, now: engine.currentDate)
                }

                Text(QueueFormatting.itemSpentLabel(for: item))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)

                TaskNextStepLine(item: item)
            }
            Spacer(minLength: 0)
            if !isHead {
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }

    private func openEditor(for item: QueueItem) {
        editingItem = QueueItemSelection(queueID: queueID, item: item)
    }

    private func canDelete(_ item: QueueItem) -> Bool {
        engine.activeSession?.queueItemID != item.id
    }

    private func delete(_ item: QueueItem) {
        withAnimation {
            engine.deleteQueueItem(item.id, in: queueID)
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
                    .selectionDisabled()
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
