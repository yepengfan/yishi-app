import SwiftUI
import YishiCore

/// The Queue page: the focus time of this week, then one card with the first item for every queue.
public struct QueueScreenView: View {
    @Bindable private var engine: PomodoroEngine
    private let overrideNow: Date?
    private let onOpenQueue: ((UUID) -> Void)?
    private let onLaunchFocus: (TimerTarget) -> Void
    private let initialDemoOpenDetail: Bool

    @Environment(TimerQuestions.self) private var questions: TimerQuestions?
    @Environment(UnsavedChanges.self) private var unsavedChanges: UnsavedChanges?
    @Environment(TouchFeedback.self) private var touchFeedback: TouchFeedback?
    @State private var showingCreateSheet: Bool = false
    @State private var selectedDetailQueueID: UUID?
    @State private var pendingQueueTimer: TimerTarget?
    @State private var editingHead: QueueItemSelection?
    @State private var appliedDemoSheet: Bool = false

    public init(
        engine: PomodoroEngine,
        overrideNow: Date? = nil,
        initialDemoOpenDetail: Bool = false,
        onOpenQueue: ((UUID) -> Void)? = nil,
        onLaunchFocus: @escaping (TimerTarget) -> Void
    ) {
        self.engine = engine
        self.overrideNow = overrideNow
        self.initialDemoOpenDetail = initialDemoOpenDetail
        self.onOpenQueue = onOpenQueue
        self.onLaunchFocus = onLaunchFocus
    }

    public var body: some View {
        let now = overrideNow ?? engine.currentDate
        let evaluations = BudgetedQueueEngine.sortedByName(engine.queueEvaluations(at: now))

        Group {
            if evaluations.isEmpty {
                emptyStateView
            } else {
                queueList(evaluations)
            }
        }
        .background(YishiPalette.canvasBackground.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            // The sheet of a queue shows its own.
            if selectedDetailQueueID == nil { UndoPill(engine: engine, page: .queues, overrideNow: overrideNow) }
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
                .asksTimerQuestionsOverPage(engine: engine)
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
                .asksTimerQuestionsOverPage(engine: engine)
        }
        #endif
        .sheet(item: detailSelectionBinding, onDismiss: launchPendingQueueTimer) { selection in
            QueueDetailSheet(
                engine: engine,
                queueID: selection.id,
                overrideNow: overrideNow,
                onLaunchFocus: { pendingQueueTimer = $0 }
            )
            .asksTimerQuestionsOverPage(engine: engine)
        }
        .task {
            engine.purgeExpiredQueueItemUndo(at: overrideNow ?? engine.currentDate)
            #if DEBUG
            if initialDemoOpenDetail && !appliedDemoSheet,
               let reading = engine.queues.first(where: { $0.id == DebugQueueSeedData.readingQueueID }) ?? engine.queues.first {
                appliedDemoSheet = true
                openDetail(reading.id)
            }
            #endif
        }
    }

    private var headEditorPresented: Binding<Bool> {
        Binding(get: { editingHead != nil }, set: { isPresented in
            if !isPresented { unsavedChanges.leave { editingHead = nil } }
        })
    }

    private func headEditor(_ selection: QueueItemSelection, embedded: Bool) -> some View {
        QueueItemEditor(engine: engine, selection: selection, embedded: embedded) {
            if editingHead?.item.id == selection.item.id { editingHead = nil }
        }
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
                """
                Keep activities like reading or language study in order. Set a time budget to count focus toward a target.
                """,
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

    private func listInsets(top: CGFloat, bottom: CGFloat) -> EdgeInsets {
        #if os(iOS)
        EdgeInsets(top: top, leading: 16, bottom: bottom, trailing: 16)
        #else
        EdgeInsets(top: top, leading: 20, bottom: bottom, trailing: 20)
        #endif
    }

    private func queueList(_ evaluations: [BudgetedQueueEvaluation]) -> some View {
        let summary = BudgetedQueueEngine.weeklySummary(from: evaluations)
        return List {
            // Without a time budget there is nothing to measure this week against.
            if summary != .empty {
                QueueWeekOverview(summary: summary)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(listInsets(top: 10, bottom: 8))
            }
            queueCards(evaluations)
        }
        .listStyle(.plain)
        .accessibilityIdentifier("queue-overview")
        .scrollContentBackground(.hidden)
    }

    private func queueCards(_ evaluations: [BudgetedQueueEvaluation]) -> some View {
        ForEach(evaluations) { evaluation in
            QueueCardRow(
                engine: engine,
                evaluation: evaluation,
                onOpenDetail: { openDetail(evaluation.queue.id) },
                onOpenHead: { item in
                    guard item.id != editingHead?.item.id else { return }
                    unsavedChanges.leave {
                        editingHead = QueueItemSelection(queueID: evaluation.queue.id, item: item)
                    }
                },
                onCompleteHead: {
                    let head = evaluation.queue.headItem.map {
                        TimerTarget.queueItem(queueID: evaluation.queue.id, itemID: $0.id)
                    }
                    questions.askForTime(engine, ending: head) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            touchFeedback.press(engine) { engine.completeQueueHeadItem(in: evaluation.queue.id) }
                        }
                    }
                },
                onLaunchFocus: { item in
                    onLaunchFocus(.queueItem(queueID: evaluation.queue.id, itemID: item.id))
                }
            )
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(listInsets(top: 5, bottom: 5))
        }
    }
}

/// Identifiable wrapper used to present `QueueDetailSheet` via `.sheet(item:)`.
struct QueueSheetIdentifier: Identifiable {
    let id: UUID
}
