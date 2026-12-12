import SwiftUI
import YishiCore

/// Planning screen combining the label-free 2D quadrant slack radar with the bidirectional anti-slip Next list.
public struct PlanningScreenView: View {
    private static let tickAnchor = Date(timeIntervalSinceReferenceDate: 0)

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #if os(macOS)
    @Environment(\.taskInspectorMaxWidth) private var taskInspectorMaxWidth
    #endif
    @Bindable private var engine: PomodoroEngine
    private let calendarController: CalendarTimelineController?
    private let overrideNow: Date?
    private let initialDemoScrollToCandidates: Bool
    private let onLaunchFocus: (TimerTarget) -> Void

    @State private var showingNewTaskSheet: Bool = false
    private let externalEditingTask: Binding<TaskItem?>?
    @State private var localEditingTask: TaskItem?
    @State private var repeatingTaskToDelete: UUID?
    @State private var confirmingTaskDeletion = false
    @State private var inspectingQueueID: UUID?
    @State private var pendingQueueTimer: TimerTarget?
    @State private var scrollRequestID: UUID?
    @State private var scrollToTopToken: Int = 0
    @State private var scrollToCompletedToken: Int = 0
    @State private var isCompletedExpanded: Bool = false

    public init(
        engine: PomodoroEngine,
        calendarController: CalendarTimelineController? = nil,
        overrideNow: Date? = nil,
        initialDemoScrollToCandidates: Bool = false,
        editingTask: Binding<TaskItem?>? = nil,
        onLaunchFocus: @escaping (TimerTarget) -> Void
    ) {
        self.engine = engine
        self.calendarController = calendarController
        self.overrideNow = overrideNow
        self.initialDemoScrollToCandidates = initialDemoScrollToCandidates
        self.externalEditingTask = editingTask
        self.onLaunchFocus = onLaunchFocus
    }

    public var body: some View {
        TimelineView(.periodic(from: Self.tickAnchor, by: 60)) { context in
            let now = overrideNow ?? context.date
            let plan = engine.rankedPlan(at: now)
            let completedTasks = engine.completedTasksSortedByRecency
            #if os(macOS)
            // Keep the radar and scrollable task list inside the split view's offered height.
            GeometryReader { viewport in
                planningContent(plan: plan, completedTasks: completedTasks, now: now, width: viewport.size.width)
                    .frame(width: viewport.size.width, height: viewport.size.height)
            }
            #else
            planningContent(plan: plan, completedTasks: completedTasks, now: now)
            #endif
        }
        .background(YishiPalette.canvasBackground.ignoresSafeArea())
        .navigationTitle(YishiTab.tasks.title)
        .confirmRepeatingTaskDeletion(isPresented: $confirmingTaskDeletion) {
            if let id = repeatingTaskToDelete { engine.deleteTask(id) }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingNewTaskSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(String(localized: "New Task", bundle: .module))
                .accessibilityIdentifier("task-new")
            }
        }
        .sheet(isPresented: $showingNewTaskSheet) {
            NewTaskSheet(engine: engine, onSaved: { createdID in
                engine.inspectPlanningTask(createdID)
                scrollRequestID = createdID
            })
        }
        #if os(macOS)
        .inspector(isPresented: editingTaskPresented) {
            if let task = taskToEdit.wrappedValue {
                taskEditor(task, embedded: true)
                    .id(task.id)
                    .inspectorColumnWidth(
                        min: MacWindowLayout.inspectorMinimumWidth,
                        ideal: MacWindowLayout.inspectorMinimumWidth,
                        max: taskInspectorMaxWidth
                    )
            }
        }
        #else
        .sheet(item: taskToEdit) { task in
            taskEditor(task, embedded: false)
        }
        #endif
        .sheet(item: queueSheetBinding, onDismiss: launchPendingQueueTimer) { selection in
            QueueDetailSheet(
                engine: engine,
                queueID: selection.id,
                overrideNow: overrideNow,
                onLaunchFocus: { pendingQueueTimer = $0 }
            )
        }
        .onAppear {
            engine.purgeExpiredUndoCompletion(at: overrideNow ?? engine.currentDate)
        }
        .task {
            if let calendarController {
                await calendarController.refreshIfNeeded(for: overrideNow ?? engine.currentDate)
            }
        }
        .task(id: engine.pendingUndoCompletion?.id) {
            guard let notice = engine.pendingUndoCompletion else { return }
            let remaining = notice.remainingDisplaySeconds(at: overrideNow ?? engine.currentDate)
            if remaining <= 0 {
                engine.dismissPendingUndoCompletion(id: notice.id)
                return
            }
            do {
                try await Task.sleep(for: .seconds(remaining))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    engine.dismissPendingUndoCompletion(id: notice.id)
                }
            } catch {
                return
            }
        }
    }

    @ViewBuilder
    private func planningContent(
        plan: [PlannedTaskEvaluation],
        completedTasks: [TaskItem],
        now: Date,
        width: CGFloat = 0
    ) -> some View {
        #if os(macOS)
        let padding: CGFloat = 16
        let spacing: CGFloat = 16
        let radarWidth = max(0, width - 2 * padding - spacing) * 0.44
        HStack(alignment: .top, spacing: spacing) {
            radarSection(plan: plan, now: now, isCompact: false)
                .frame(width: radarWidth)
                .frame(maxHeight: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("planning-radar")
                #if DEBUG
                .anchorPreference(key: PlanningColumnBounds.self, value: .bounds) { [.radar: $0] }
                #endif

            VStack(spacing: 10) {
                listHeader(plan: plan)
                taskScrollList(plan: plan, completedTasks: completedTasks, now: now)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("planning-list")
            #if DEBUG
            .anchorPreference(key: PlanningColumnBounds.self, value: .bounds) { [.list: $0] }
            #endif
            .overlay(alignment: .bottom) {
                undoToastOverlay
                    .padding(.horizontal, 4)
                    .padding(.bottom, 10)
            }
        }
        .padding(padding)
        #else
        VStack(spacing: 10) {
            if !dynamicTypeSize.isAccessibilitySize {
                compactPlanningHeader(plan: plan, now: now)
            }

            taskScrollList(plan: plan, completedTasks: completedTasks, now: now)
        }
        .overlay(alignment: .bottom) {
            undoToastOverlay
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
        }
        #endif
    }

    #if os(iOS)
    private func compactPlanningHeader(plan: [PlannedTaskEvaluation], now: Date) -> some View {
        VStack(spacing: 10) {
            radarSection(plan: plan, now: now, isCompact: true)
                .padding(.horizontal, 16)
                .padding(.top, 6)

            listHeader(plan: plan)
                .padding(.horizontal, 20)
        }
    }
    #endif

    @ViewBuilder
    private var undoToastOverlay: some View {
        let referenceNow = overrideNow ?? engine.currentDate
        if let notice = engine.activeUndoCompletion(at: referenceNow) {
            PlanningUndoToastPill(notice: notice, now: referenceNow) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    _ = engine.undoTaskCompletion()
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func radarSection(
        plan: [PlannedTaskEvaluation],
        now: Date,
        isCompact: Bool
    ) -> some View {
        PlanningRadarView(
            evaluations: plan,
            selectedTaskID: engine.inspectedTaskID,
            now: now,
            isCompact: isCompact,
            onSelectTask: { taskID in
                withAnimation(.easeInOut(duration: 0.18)) {
                    engine.toggleRadarTaskInspection(taskID)
                }
                if let inspected = engine.inspectedTaskID {
                    scrollRequestID = inspected
                } else {
                    scrollToTopToken += 1
                }
            },
            onClearSelection: {
                withAnimation(.easeInOut(duration: 0.18)) {
                    engine.clearPlanningInspection()
                }
                scrollToTopToken += 1
            },
            onCommitImportance: { taskID, newScore in
                withAnimation(.easeInOut(duration: 0.22)) {
                    engine.updateImportance(for: taskID, importanceScore: newScore)
                    engine.inspectPlanningTask(taskID)
                }
                scrollRequestID = taskID
            }
        )
    }

    private func listHeader(plan: [PlannedTaskEvaluation]) -> some View {
        let nextID = plan.first?.id
        let showBackToNext = engine.inspectedTaskID != nil && engine.inspectedTaskID != nextID

        return HStack {
            Text("Priority order · \(plan.count)", bundle: .module)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)

            Spacer()

            if showBackToNext {
                Button(String(localized: "Back to Next", bundle: .module)) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        engine.clearPlanningInspection()
                    }
                    scrollToTopToken += 1
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(YishiPalette.subtleFill, in: Capsule())
                .buttonStyle(.plain)
            }
        }
    }

    private func taskScrollList(
        plan: [PlannedTaskEvaluation],
        completedTasks: [TaskItem],
        now: Date
    ) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                #if os(iOS)
                if dynamicTypeSize.isAccessibilitySize {
                    compactPlanningHeader(plan: plan, now: now)
                        .padding(.bottom, 10)
                }
                #endif
                LazyVStack(spacing: 8) {
                    if !plan.isEmpty {
                        ForEach(plan) { evaluation in
                            taskRow(for: evaluation, now: now)
                                .id(evaluation.id)
                                .contextMenu {
                                    rowContextMenu(for: evaluation)
                                }
                        }
                    } else {
                        emptyPlanView
                    }

                    queueCandidatesSection(at: now)

                    if !completedTasks.isEmpty {
                        completedSection(completedTasks: completedTasks, now: now)
                    }
                }
                #if os(iOS)
                .padding(.horizontal, 16)
                .padding(.top, 2)
                .padding(.bottom, 96)
                #else
                .padding(.trailing, 4)
                .padding(.bottom, 64)
                #endif
            }
            .accessibilityIdentifier("task-planning-scroll")
            .onAppear {
                if initialDemoScrollToCandidates {
                    proxy.scrollTo("planning-queue-candidates", anchor: .center)
                    return
                }
                guard let targetID = engine.inspectedTaskID else { return }
                proxy.scrollTo(targetID, anchor: .center)
            }
            .onChange(of: engine.inspectedTaskID) { _, targetID in
                guard let targetID else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(targetID, anchor: .center)
                }
            }
            .onChange(of: scrollRequestID) { _, targetID in
                guard let targetID else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(targetID, anchor: .center)
                }
                scrollRequestID = nil
            }
            .onChange(of: scrollToTopToken) { _, _ in
                guard let firstID = plan.first?.id else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(firstID, anchor: .top)
                }
            }
            .onChange(of: scrollToCompletedToken) { _, _ in
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo("completed-section-bottom", anchor: .bottom)
                }
            }
        }
    }

    private func completedSection(completedTasks: [TaskItem], now: Date) -> some View {
        PlanningCompletedDisclosureSection(
            completedTasks: completedTasks,
            isExpanded: isCompletedExpanded,
            now: now,
            actualMinutes: { engine.actualMinutes(for: $0) },
            canDelete: { engine.activeSession?.taskID != $0 },
            onToggleExpanded: {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isCompletedExpanded.toggle()
                }
                if isCompletedExpanded {
                    scrollToCompletedToken += 1
                }
            },
            onRestore: { taskID in
                withAnimation(.easeInOut(duration: 0.2)) {
                    _ = engine.restoreTask(taskID)
                }
            },
            onInspect: openTaskDetails,
            onDelete: { engine.deleteTask($0) }
        )
    }

    private var emptyPlanView: some View {
        ContentUnavailableView {
            Label(String(localized: "No tasks yet", bundle: .module), systemImage: "square.grid.2x2")
        } description: {
            Text("Add a task to see it on the radar based on its importance and time remaining.", bundle: .module)
        } actions: {
            Button(String(localized: "New Task", bundle: .module)) {
                showingNewTaskSheet = true
            }
            .buttonStyle(.borderedProminent)
            .tint(YishiPalette.focus)
        }
        .padding(.top, 20)
    }

    @ViewBuilder
    private func taskRow(for evaluation: PlannedTaskEvaluation, now: Date) -> some View {
        let isSelected = engine.inspectedTaskID == evaluation.id
        if evaluation.rank == 1 {
            PlanningNextHeroRow(
                engine: engine,
                evaluation: evaluation,
                pips: engine.effortPips(for: evaluation.task, at: now),
                isSelected: isSelected,
                now: now,
                onTap: { openTaskDetails(evaluation.task) },
                onComplete: { completeTask(evaluation.id) },
                onLaunchFocus: { onLaunchFocus(.task(evaluation.id)) }
            )
        } else {
            PlanningStandardTaskRow(
                engine: engine,
                evaluation: evaluation,
                isSelected: isSelected,
                now: now,
                onTap: { openTaskDetails(evaluation.task) },
                onComplete: { completeTask(evaluation.id) },
                onLaunchFocus: { onLaunchFocus(.task(evaluation.id)) }
            )
        }
    }
}

private extension PlanningScreenView {
    var taskToEdit: Binding<TaskItem?> { externalEditingTask ?? $localEditingTask }

    @ViewBuilder
    func rowContextMenu(for evaluation: PlannedTaskEvaluation) -> some View {
        Button {
            onLaunchFocus(.task(evaluation.id))
        } label: {
            Label(String(localized: "Start Focus", bundle: .module), systemImage: "play.fill")
        }

        Button {
            openTaskDetails(evaluation.task)
        } label: {
            Label(String(localized: "Edit Task", bundle: .module), systemImage: "pencil")
        }

        Button {
            completeTask(evaluation.id)
        } label: {
            Label(String(localized: "Mark Complete", bundle: .module), systemImage: "checkmark.circle")
        }

        if engine.activeSession?.taskID != evaluation.id {
            Divider()
            Button(role: .destructive) {
                if evaluation.task.recurrence != nil {
                    repeatingTaskToDelete = evaluation.id
                    confirmingTaskDeletion = true
                } else {
                    engine.deleteTask(evaluation.id)
                }
            } label: {
                Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
            }
        }
    }

    func openTaskDetails(_ task: TaskItem) {
        engine.inspectPlanningTask(task.id)
        taskToEdit.wrappedValue = task
    }

    func completeTask(_ id: UUID) {
        withAnimation(.easeInOut(duration: 0.2)) {
            _ = engine.completeTask(id)
        }
    }

    var editingTaskPresented: Binding<Bool> {
        Binding(get: { taskToEdit.wrappedValue != nil }, set: { if !$0 { taskToEdit.wrappedValue = nil } })
    }

    func taskEditor(_ task: TaskItem, embedded: Bool) -> some View {
        NewTaskSheet(
            engine: engine, editingTask: task, embedded: embedded, onClose: { taskToEdit.wrappedValue = nil },
            onSaved: { updatedID in
                engine.inspectPlanningTask(updatedID)
                scrollRequestID = updatedID
            }
        )
    }

    func launchPendingQueueTimer() {
        guard let target = pendingQueueTimer else { return }
        pendingQueueTimer = nil
        onLaunchFocus(target)
    }

    var queueSheetBinding: Binding<QueueSheetIdentifier?> {
        Binding(
            get: { inspectingQueueID.map(QueueSheetIdentifier.init) },
            set: { inspectingQueueID = $0?.id }
        )
    }

    @ViewBuilder
    func queueCandidatesSection(at now: Date) -> some View {
        let candidates = resolvedQueueCandidates(at: now)
        if !candidates.isEmpty {
            PlanningQueueCandidatesSection(
                candidates: candidates,
                onInspectQueue: { queueID in
                    inspectingQueueID = queueID
                },
                onLaunchQueueFocus: { queueID in
                    if let item = engine.queues.first(where: { $0.id == queueID })?.headItem {
                        onLaunchFocus(.queueItem(queueID: queueID, itemID: item.id))
                    }
                }
            )
            .id("planning-queue-candidates")
        }
    }

    func resolvedQueueCandidates(at now: Date) -> [QueuePlanningCandidate] {
        let freeMinutes: Int?
        if let calendarController,
           calendarController.authorizationState == .fullAccess {
            let busyEvents = engine.visibleBusyEvents(from: calendarController.events)
            freeMinutes = BudgetedQueueEngine.todayFreeMinutes(now: now, busyEvents: busyEvents)
        } else {
            freeMinutes = nil
        }
        return engine.planningQueueCandidates(
            at: now,
            todayFreeMinutes: freeMinutes,
            maxCount: 2
        )
    }
}
