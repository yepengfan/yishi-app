import SwiftUI
import YishiCore

/// Full queue list & budget settings sheet presented from Queue cards and Planning soft candidates.
public struct QueueDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Bindable private var engine: PomodoroEngine
    private let queueID: UUID
    private let overrideNow: Date?
    private let onLaunchFocus: (() -> Void)?

    @State private var quickAddTitle: String = ""
    @State private var isCompletedExpanded: Bool = false
    @State private var showingDeleteConfirm: Bool = false

    public init(
        engine: PomodoroEngine,
        queueID: UUID,
        overrideNow: Date? = nil,
        onLaunchFocus: (() -> Void)? = nil
    ) {
        self.engine = engine
        self.queueID = queueID
        self.overrideNow = overrideNow
        self.onLaunchFocus = onLaunchFocus
    }

    private var currentQueue: BudgetedQueue? {
        engine.queues.first(where: { $0.id == queueID })
    }

    public var body: some View {
        NavigationStack {
            Group {
                if let queue = currentQueue,
                   let evaluation = engine.queueEvaluation(for: queueID, at: overrideNow ?? engine.currentDate) {
                    detailList(queue: queue, evaluation: evaluation)
                } else {
                    ContentUnavailableView("队列已移除", systemImage: "line.3.horizontal.decrease")
                }
            }
            .navigationTitle(currentQueue?.name ?? "队列详情")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") {
                        dismiss()
                    }
                }
                if let queue = currentQueue {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            if queue.headItem != nil {
                                Button {
                                    engine.launchFocus(onQueueID: queue.id)
                                    dismiss()
                                    onLaunchFocus?()
                                } label: {
                                    Label("开始专注队头", systemImage: "play.fill")
                                }
                            }

                            if engine.activeSession?.queueID != queue.id {
                                Divider()
                                Button(role: .destructive) {
                                    showingDeleteConfirm = true
                                } label: {
                                    Label("删除队列", systemImage: "trash")
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel("队列操作")
                    }
                }
            }
            .confirmationDialog(
                "确认删除此队列？",
                isPresented: $showingDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("删除队列", role: .destructive) {
                    engine.deleteQueue(queueID)
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 520, minHeight: 500)
        #endif
    }

    private func detailList(queue: BudgetedQueue, evaluation: BudgetedQueueEvaluation) -> some View {
        let openItems = queue.openItems
        let completedItems = queue.completedItems

        return List {
            budgetSettingsSection(queue: queue, evaluation: evaluation)
            quickAddSection(queue: queue)
            openItemsSection(queue: queue, openItems: openItems)
            if !completedItems.isEmpty {
                completedItemsSection(queue: queue, completedItems: completedItems)
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
    }

    private func budgetSettingsSection(
        queue: BudgetedQueue,
        evaluation: BudgetedQueueEvaluation
    ) -> some View {
        let isDailyBinding = Binding<Bool>(
            get: { queue.cadence.isDaily },
            set: { newIsDaily in
                let converted = queue.cadence.converted(toDaily: newIsDaily)
                engine.updateQueue(queue.id, cadence: converted)
            }
        )
        let targetBinding = Binding<Int>(
            get: { queue.cadence.targetMinutes },
            set: { newMinutes in
                let updated: BudgetCadence = queue.cadence.isDaily
                    ? .daily(targetMinutes: newMinutes)
                    : .weekly(targetMinutes: newMinutes)
                engine.updateQueue(queue.id, cadence: updated)
            }
        )
        let step = queue.cadence.isDaily ? 5 : 15
        let range = queue.cadence.isDaily
            ? 10...BudgetCadence.maxDailyMinutes
            : 30...BudgetCadence.maxWeeklyMinutes
        let accentColor = YishiPalette.queueAccent(for: queue.accent)

        return Section {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(queue.cadence.isDaily ? "今日预算进度" : "本周预算进度")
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

            Picker("预算周期", selection: isDailyBinding) {
                Text("按周").tag(false)
                Text("按天").tag(true)
            }
            .pickerStyle(.segmented)

            Stepper(value: targetBinding, in: range, step: step) {
                HStack {
                    Text(queue.cadence.isDaily ? "每日目标" : "每周目标")
                    Spacer()
                    Text(QueueFormatting.compactMinutes(queue.cadence.targetMinutes))
                        .font(.body.weight(.semibold).monospacedDigit())
                }
            }
        } footer: {
            Text(
                "\(QueueFormatting.cadencePillText(queue.cadence)) · \(QueueFormatting.cadenceConversionHint(for: queue.cadence))"
            )
            .monospacedDigit()
        }
    }

    private func quickAddSection(queue: BudgetedQueue) -> some View {
        Section {
            HStack(spacing: 8) {
                TextField("输入标题回车入队", text: $quickAddTitle)
                    .submitLabel(.done)
                    .onSubmit {
                        submitQuickAdd(to: queue.id)
                    }

                Button {
                    submitQuickAdd(to: queue.id)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(
                            quickAddTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? Color.secondary.opacity(0.4)
                                : YishiPalette.focus
                        )
                }
                .buttonStyle(.plain)
                .disabled(quickAddTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("添加到队列")
            }
        }
    }

    private func openItemsSection(queue: BudgetedQueue, openItems: [QueueItem]) -> some View {
        Section {
            if openItems.isEmpty {
                Text("队列已空，在上方输入标题即可快速入队。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                Text("待推进 · \(openItems.count) 项")
                    .monospacedDigit()
                Spacer()
                if openItems.count > 1 {
                    Text("长按拖动可调整顺位")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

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
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("完成 \(item.title)")

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(isHead ? "队头" : "#\(index + 1)")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(isHead ? YishiPalette.focus : .secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            isHead ? YishiPalette.focusTrack : YishiPalette.subtleFill,
                            in: Capsule()
                        )

                    Text(item.title)
                        .font(.subheadline.weight(isHead ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                }

                Text(QueueFormatting.itemSpentLabel(for: item))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isHead {
                Button {
                    engine.launchFocus(onQueueID: queue.id)
                    dismiss()
                    onLaunchFocus?()
                } label: {
                    Image(systemName: "play.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 30, height: 30)
                        .background(YishiPalette.subtleFill, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("开始专注 \(item.title)")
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
                Label("上移一位", systemImage: "arrow.up")
            }
        }
        if index < totalCount - 1 {
            Button {
                engine.moveOpenQueueItem(in: queue.id, itemID: item.id, by: 1)
            } label: {
                Label("下移一位", systemImage: "arrow.down")
            }
        }
        Button {
            _ = engine.completeQueueItem(item.id, in: queue.id)
        } label: {
            Label("标记完成", systemImage: "checkmark.circle")
        }
        if engine.activeSession?.queueItemID != item.id {
            Divider()
            Button(role: .destructive) {
                engine.deleteQueueItem(item.id, in: queue.id)
            } label: {
                Label("删除", systemImage: "trash")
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
                        .accessibilityLabel("恢复 \(item.title)")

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
                Text("已完成 · \(completedItems.count) 项")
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
