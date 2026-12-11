import SwiftUI
import YishiCore

/// Budgeted Queue tab featuring unified weekly summary, native Apple Contacts A-Z section index,
/// low-cognitive-load single-head cards, and 3.5s reversible undo.
public struct QueueScreenView: View {
    @Bindable private var engine: PomodoroEngine
    private let calendarController: CalendarTimelineController?
    private let overrideNow: Date?
    private let onOpenQueue: ((UUID) -> Void)?
    private let onLaunchFocus: (TimerTarget) -> Void
    private let initialDemoOpenDetail: Bool

    @State private var showingCreateSheet: Bool = false
    @State private var selectedDetailQueueID: UUID?
    @State private var pendingQueueTimer: TimerTarget?
    @State private var editingHead: QueueItemSelection?
    @State private var appliedDemoSheet: Bool = false

    public init(
        engine: PomodoroEngine,
        calendarController: CalendarTimelineController? = nil,
        overrideNow: Date? = nil,
        initialDemoOpenDetail: Bool = false,
        onOpenQueue: ((UUID) -> Void)? = nil,
        onLaunchFocus: @escaping (TimerTarget) -> Void
    ) {
        self.engine = engine
        self.calendarController = calendarController
        self.overrideNow = overrideNow
        self.initialDemoOpenDetail = initialDemoOpenDetail
        self.onOpenQueue = onOpenQueue
        self.onLaunchFocus = onLaunchFocus
    }

    public var body: some View {
        let now = overrideNow ?? engine.currentDate
        let evaluations = engine.queueEvaluations(at: now)
        let summary = BudgetedQueueEngine.weeklySummary(from: evaluations)
        let sections = BudgetedQueueEngine.sections(from: evaluations)
        let freeMinutes = resolvedTodayFreeMinutes(at: now)

        Group {
            if evaluations.isEmpty {
                emptyStateView
            } else {
                populatedQueueList(
                    summary: summary,
                    sections: sections,
                    todayFreeMinutes: freeMinutes
                )
            }
        }
        .background(YishiPalette.canvasBackground.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            undoToastOverlay(at: now)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
        }
        .navigationTitle(YishiTab.queue.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingCreateSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(String(localized: "New Queue", bundle: .module))
            }
        }
        .sheet(isPresented: $showingCreateSheet) {
            CreateQueueSheet(engine: engine)
        }
        #if os(macOS)
        .inspector(isPresented: headEditorPresented) {
            if let selection = editingHead {
                headEditor(selection, embedded: true)
                    .id(selection.id)
                    .inspectorColumnWidth(min: 270, ideal: 310, max: 420)
            }
        }
        #else
        .sheet(item: $editingHead) { selection in
            headEditor(selection, embedded: false)
        }
        #endif
        .sheet(item: detailSelectionBinding, onDismiss: launchPendingQueueTimer) { selection in
            QueueDetailSheet(
                engine: engine,
                queueID: selection.id,
                overrideNow: overrideNow,
                onLaunchFocus: { pendingQueueTimer = $0 }
            )
        }
        .task {
            let reference = overrideNow ?? engine.currentDate
            engine.purgeExpiredQueueItemUndo(at: reference)
            if let calendarController {
                await calendarController.refreshIfNeeded(for: reference)
            }
            #if DEBUG
            if initialDemoOpenDetail && !appliedDemoSheet,
               let reading = engine.queues.first(where: { $0.id == DebugQueueSeedData.readingQueueID }) ?? engine.queues.first {
                appliedDemoSheet = true
                openDetail(reading.id)
            }
            #endif
        }
        .task(id: engine.pendingQueueItemUndo?.id) {
            guard let notice = engine.pendingQueueItemUndo else { return }
            let remaining = notice.remainingDisplaySeconds(at: overrideNow ?? engine.currentDate)
            if remaining <= 0 {
                engine.dismissPendingQueueItemUndo(id: notice.id)
                return
            }
            do {
                try await Task.sleep(for: .seconds(remaining))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    engine.dismissPendingQueueItemUndo(id: notice.id)
                }
            } catch {
                return
            }
        }
    }

    private var headEditorPresented: Binding<Bool> {
        Binding(get: { editingHead != nil }, set: { if !$0 { editingHead = nil } })
    }

    private func headEditor(_ selection: QueueItemSelection, embedded: Bool) -> some View {
        QueueItemEditor(engine: engine, selection: selection, embedded: embedded) { editingHead = nil }
    }

    private func launchPendingQueueTimer() {
        guard let target = pendingQueueTimer else { return }
        pendingQueueTimer = nil
        onLaunchFocus(target)
    }

    private func openDetail(_ queueID: UUID) {
        if let onOpenQueue {
            onOpenQueue(queueID)
        } else {
            selectedDetailQueueID = queueID
        }
    }

    private var detailSelectionBinding: Binding<QueueSheetIdentifier?> {
        Binding(
            get: { selectedDetailQueueID.map(QueueSheetIdentifier.init) },
            set: { selectedDetailQueueID = $0?.id }
        )
    }

    private var emptyStateView: some View {
        ContentUnavailableView {
            Label(String(localized: "No queues yet", bundle: .module), systemImage: "line.3.horizontal.decrease")
        } description: {
            Text(
                "Set a recurring time budget for activities like reading or language study. Focus sessions count toward it.",
                bundle: .module
            )
        } actions: {
            Button(String(localized: "New Queue", bundle: .module)) {
                showingCreateSheet = true
            }
            .buttonStyle(.borderedProminent)
            .tint(YishiPalette.focus)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var listCardInsets: EdgeInsets {
        #if os(iOS)
        EdgeInsets(
            top: 5,
            leading: QueueScreenLayout.cardLeadingInset,
            bottom: 5,
            trailing: QueueScreenLayout.iOSCardTrailingInset
        )
        #else
        EdgeInsets(
            top: 5,
            leading: QueueScreenLayout.macOSCardHorizontalInset,
            bottom: 5,
            trailing: QueueScreenLayout.macOSCardHorizontalInset
        )
        #endif
    }

    private var listSummaryInsets: EdgeInsets {
        #if os(iOS)
        EdgeInsets(
            top: 8,
            leading: QueueScreenLayout.cardLeadingInset,
            bottom: 6,
            trailing: QueueScreenLayout.iOSCardTrailingInset
        )
        #else
        EdgeInsets(
            top: 10,
            leading: QueueScreenLayout.macOSCardHorizontalInset,
            bottom: 6,
            trailing: QueueScreenLayout.macOSCardHorizontalInset
        )
        #endif
    }

    private func populatedQueueList(
        summary: WeeklyQueueBudgetSummary,
        sections: [BudgetedQueueSection],
        todayFreeMinutes: Int?
    ) -> some View {
        List {
            Section {
                QueueWeeklySummaryCard(
                    summary: summary,
                    todayFreeMinutes: todayFreeMinutes
                )
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(listSummaryInsets)
            }

            ForEach(sections) { section in
                Section {
                    ForEach(section.evaluations) { evaluation in
                        QueueCardRow(
                            engine: engine,
                            evaluation: evaluation,
                            onOpenDetail: {
                                openDetail(evaluation.queue.id)
                            },
                            onOpenHead: { item in
                                editingHead = QueueItemSelection(queueID: evaluation.queue.id, item: item)
                            },
                            onCompleteHead: {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    _ = engine.completeQueueHeadItem(in: evaluation.queue.id)
                                }
                            },
                            onLaunchFocus: { item in
                                onLaunchFocus(.queueItem(queueID: evaluation.queue.id, itemID: item.id))
                            }
                        )
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(listCardInsets)
                    }
                } header: {
                    Text(section.letter)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(nil)
                        #if os(iOS)
                        .padding(.leading, 4)
                        #else
                        .padding(.leading, 8)
                        #endif
                }
                .sectionIndexLabel(section.letter)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        #if os(iOS)
        .listSectionSpacing(.compact)
        .listSectionIndexVisibility(.visible)
        #endif
    }

    @ViewBuilder
    private func undoToastOverlay(at now: Date) -> some View {
        if let notice = engine.activeQueueItemUndo(at: now) {
            QueueUndoToastPill(notice: notice) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    _ = engine.undoPendingQueueItemCompletion()
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func resolvedTodayFreeMinutes(at now: Date) -> Int? {
        guard let calendarController,
              calendarController.authorizationState == .fullAccess else {
            return nil
        }
        let busyEvents = engine.visibleBusyEvents(from: calendarController.events)
        return BudgetedQueueEngine.todayFreeMinutes(now: now, busyEvents: busyEvents)
    }
}

/// Identifiable wrapper used to present `QueueDetailSheet` via `.sheet(item:)`.
struct QueueSheetIdentifier: Identifiable {
    let id: UUID
}
