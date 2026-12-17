import SwiftUI
import YishiCore

extension EnvironmentValues {
    @Entry var scheduleTaskToReveal: Binding<UUID?>?
}

/// Planning screen combining the label-free 2D quadrant slack radar with the bidirectional anti-slip Next list.
public struct PlanningScreenView: View {
    private static let tickAnchor = Date(timeIntervalSinceReferenceDate: 0)

    @Environment(\.scheduleTaskToReveal) private var scheduleTaskToReveal
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.planningReminderPresentation) private var reminderPresentation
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
    @AppStorage("planning.laterExpanded") private var isLaterExpanded = false
    @State private var groupingDate: Date
    @State private var scrollTarget: PlanningScrollTarget?
    @State private var laterHighlight: UUID?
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
        _groupingDate = State(initialValue: engine.currentDate)
    }

    public var body: some View {
        TimelineView(.periodic(from: Self.tickAnchor, by: 60)) { _ in
            let now = overrideNow ?? engine.currentDate
            let plan = engine.rankedPlan(at: now)
            let evaluationsByID = Dictionary(uniqueKeysWithValues: plan.map { ($0.id, $0) })
            let groups = taskGroups(for: engine.planningListOrder(for: plan))
            let main = groups.main.compactMap { evaluationsByID[$0.id] }
            let later = groups.later.compactMap { evaluationsByID[$0.id] }
            #if os(macOS)
            // Keep the radar and scrollable task list inside the split view's offered height.
            GeometryReader { viewport in
                planningContent(plan: plan, main: main, later: later, now: now, width: viewport.size.width)
                    .frame(width: viewport.size.width, height: viewport.size.height)
            }
            #else
            planningContent(plan: plan, main: main, later: later, now: now)
            #endif
        }
        .contentShape(Rectangle())
        .onTapGesture { dismissRadarInspection() }
        #if os(macOS)
        .background { PlanningRadarDismissShortcut(enabled: engine.inspectedTaskID != nil) { dismissRadarInspection() } }
        #endif
        .background(YishiPalette.canvasBackground.ignoresSafeArea())
        .navigationTitle(YishiTab.tasks.title)
        .confirmRepeatingTaskDeletion(isPresented: $confirmingTaskDeletion) {
            if let id = repeatingTaskToDelete { removeTask(id) }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            #if DEBUG
            PlanningTestClockToolbar()
            #endif
            ToolbarItem(placement: .primaryAction) {
                Button {
                    dismissRadarInspection()
                    showingNewTaskSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(String(localized: "New Task", bundle: .module))
                .accessibilityIdentifier("task-new")
            }
        }
        .sheet(isPresented: $showingNewTaskSheet) {
            NewTaskSheet(engine: engine, onSaved: taskSaved)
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
            refreshGroupingDate()
            engine.purgeExpiredUndoCompletion(at: overrideNow ?? engine.currentDate)
        }
        .onDisappear(perform: dismissReminderHighlights)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshGroupingDate() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refreshGroupingDate()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            refreshGroupingDate()
        }
        .task(id: laterHighlight) {
            guard laterHighlight != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { laterHighlight = nil }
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
        main: [PlannedTaskEvaluation],
        later: [PlannedTaskEvaluation],
        now: Date,
        width: CGFloat = 0
    ) -> some View {
        let list = taskScrollList(plan: plan, main: main, later: later, now: now)
        #if os(macOS)
        let padding: CGFloat = 16
        let spacing: CGFloat = 16
        let radarWidth = max(0, width - 2 * padding - spacing) * 0.44
        HStack(alignment: .top, spacing: spacing) {
            radarSection(plan: plan, nextID: main.first?.id, now: now, isCompact: false)
                .frame(width: radarWidth)
                .frame(maxHeight: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("planning-radar")
                #if DEBUG
                .anchorPreference(key: PlanningColumnBounds.self, value: .bounds) { [.radar: $0] }
                #endif

            list
                .safeAreaBar(edge: .top, spacing: 10) { listHeader(plan: main) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("planning-list")
                #if DEBUG
                .anchorPreference(key: PlanningColumnBounds.self, value: .bounds) { [.list: $0] }
                #endif
        }
        .padding(padding)
        #else
        if dynamicTypeSize.isAccessibilitySize {
            list
        } else {
            VStack(spacing: 10) {
                compactPlanningRadar(plan: plan, nextID: main.first?.id, now: now)

                list.safeAreaBar(edge: .top, spacing: 10) {
                    listHeader(plan: main)
                        .padding(.horizontal, 20)
                }
            }
        }
        #endif
    }

    #if os(iOS)
    private func compactPlanningRadar(plan: [PlannedTaskEvaluation], nextID: UUID?, now: Date) -> some View {
        radarSection(plan: plan, nextID: nextID, now: now, isCompact: true)
            .padding(.horizontal, 16)
            .padding(.top, 6)
    }
    #endif

    private func radarSection(
        plan: [PlannedTaskEvaluation],
        nextID: UUID?,
        now: Date,
        isCompact: Bool
    ) -> some View {
        PlanningRadarView(
            evaluations: plan,
            nextTaskID: nextID,
            selectedTaskID: engine.inspectedTaskID,
            now: now,
            isCompact: isCompact,
            onSelectTask: selectRadarTask,
            onActivateCallout: revealTask,
            onDismissCallout: { dismissRadarInspection() },
            onClearSelection: { dismissRadarInspection(scrollTo: .top) },
            onCommitImportance: { taskID, newScore in
                withAnimation(.easeInOut(duration: 0.22)) {
                    engine.updateImportance(for: taskID, importanceScore: newScore)
                    engine.inspectPlanningTask(taskID)
                }
                revealTask(taskID)
            }
        )
    }

    private func listHeader(plan: [PlannedTaskEvaluation]) -> some View {
        let nextID = plan.first?.id
        let showBackToNext = engine.inspectedTaskID != nil && engine.inspectedTaskID != nextID

        return Text("Priority order · \(plan.count)", bundle: .module)
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .trailing) {
                if showBackToNext {
                    Button(String(localized: "Back to Next", bundle: .module)) {
                        dismissRadarInspection(scrollTo: .top)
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
        main: [PlannedTaskEvaluation],
        later: [PlannedTaskEvaluation],
        now: Date
    ) -> some View {
        let completed = engine.completedTasksSortedByRecency
        let onUserInteraction = { dismissRadarInspection() }
        return PlanningTaskScrollView(target: $scrollTarget, onUserInteraction: onUserInteraction) {
            #if os(iOS)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 10) {
                    compactPlanningRadar(plan: plan, nextID: main.first?.id, now: now)
                    listHeader(plan: main)
                        .padding(.horizontal, 20)
                }
                .padding(.bottom, 10)
            }
            #endif
        } rows: {
            ForEach(main) { evaluation in
                taskRow(for: evaluation, now: now, isNext: evaluation.id == main.first?.id)
            }
            if plan.isEmpty { PlanningEmptyTasks { showingNewTaskSheet = true } }
        } footer: {
            PlanningQueueCandidateSection(
                engine: engine, calendarController: calendarController, now: now,
                onInspectQueue: { inspectingQueueID = $0 }, onLaunchFocus: onLaunchFocus
            )
            if !later.isEmpty {
                PlanningLaterDisclosure(
                    count: later.count, isExpanded: $isLaterExpanded, isHighlighted: laterHighlight != nil
                ) {
                    ForEach(later) { evaluation in
                        taskRow(for: evaluation, now: now, showsCalendarDate: true)
                            .background {
                                if scrollTarget == .laterTask(evaluation.id) {
                                    GeometryReader { geometry in
                                        Color.clear.preference(
                                            key: PlanningLaterRowPosition.self,
                                            value: geometry.frame(in: .named(PlanningLaterRowPosition.coordinateSpace)).midY
                                        )
                                    }
                                }
                            }
                    }
                }
            }
            if !completed.isEmpty {
                completedSection(completedTasks: completed, now: now)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PlanningUndoCompletion(engine: engine, referenceNow: overrideNow ?? engine.currentDate)
        }
        .onAppear {
            if initialDemoScrollToCandidates {
                scrollTarget = .candidates
            } else if let id = engine.inspectedTaskID {
                revealTask(id)
            }
        }
        .onChange(of: scheduleTaskToReveal?.wrappedValue, initial: true) { _, target in
            guard let target else { return }
            scheduleTaskToReveal?.wrappedValue = nil
            revealScheduleTask(target)
        }
        .onChange(of: engine.inspectedTaskID) { _, target in
            guard scrollTarget == nil, let target else { return }
            revealTask(target)
        }
        .onChange(of: reminderPresentation.wrappedValue.pendingReveal, initial: true) { _, _ in
            guard let reveal = reminderPresentation.wrappedValue.takeReveal() else { return }
            showReminderTasks(reveal, main: main, later: later)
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
                    scrollTarget = .completed
                }
            },
            onRestore: { taskID in
                dismissReminderHighlights()
                withAnimation(.easeInOut(duration: 0.2)) {
                    _ = engine.restoreTask(taskID)
                }
            },
            onInspect: openTaskDetails,
            onDelete: removeTask
        )
    }

    private func taskRow(
        for evaluation: PlannedTaskEvaluation, now: Date, isNext: Bool = false, showsCalendarDate: Bool = false
    ) -> some View {
        PlanningTaskRow(
            engine: engine, evaluation: evaluation, now: now, isNext: isNext, showsCalendarDate: showsCalendarDate,
            isReminderHighlighted: reminderPresentation.wrappedValue.highlightedTaskIDs.contains(evaluation.id),
            onTap: { openTaskDetails(evaluation.task) },
            onComplete: { completeTask(evaluation.id) },
            onLaunchFocus: {
                dismissReminderHighlights()
                onLaunchFocus(.task(evaluation.id))
            },
            onDelete: { deleteTask(evaluation.task) }
        )
        .id(evaluation.id)
    }
}

private extension PlanningScreenView {
    var taskToEdit: Binding<TaskItem?> { externalEditingTask ?? $localEditingTask }

    func showReminderTasks(_ reveal: TaskReminderReveal, main: [PlannedTaskEvaluation], later: [PlannedTaskEvaluation]) {
        showingNewTaskSheet = false
        inspectingQueueID = nil
        let visible = Set((main + later).map(\.id))
        let highlighted = Set(reveal.taskIDs)
        if later.contains(where: { highlighted.contains($0.id) }) { isLaterExpanded = true }
        if let first = reveal.taskIDs.first(where: visible.contains) { revealTask(first) }
    }

    func refreshGroupingDate() {
        groupingDate = engine.currentDate
    }

    func taskGroups(for tasks: [TaskItem]) -> PlanningTaskGroups {
        PlanningTaskGroups(tasks: tasks, now: overrideNow ?? groupingDate, calendar: calendar, timeZone: timeZone)
    }

    func isTaskInLater(_ id: UUID) -> Bool {
        let tasks = engine.tasks.filter { $0.id == id }
        return !taskGroups(for: tasks).later.isEmpty
    }

    func selectRadarTask(_ id: UUID) {
        dismissReminderHighlights()
        withAnimation(.easeInOut(duration: 0.18)) {
            engine.toggleRadarTaskInspection(id)
        }
        if let inspected = engine.inspectedTaskID {
            revealTask(inspected)
        } else {
            scrollTarget = .top
        }
    }

    func dismissRadarInspection(scrollTo destination: PlanningScrollTarget? = nil) {
        let target = PlanningScrollTarget.afterUserInteraction(pending: scrollTarget, scrollingTo: destination)
        if target != scrollTarget { scrollTarget = target }
        guard engine.inspectedTaskID != nil else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            engine.clearPlanningInspection()
        }
    }

    func dismissReminderHighlights() {
        guard !reminderPresentation.wrappedValue.highlightedTaskIDs.isEmpty else { return }
        reminderPresentation.wrappedValue.dismissHighlights()
        if scrollTarget?.isTaskReveal == true { scrollTarget = nil }
    }

    func revealTask(_ id: UUID) {
        let isLater = isTaskInLater(id)
        if isLater {
            isLaterExpanded = true
        }
        scrollTarget = isLater ? .laterTask(id) : .task(id)
    }

    private func revealScheduleTask(_ id: UUID) {
        guard let task = engine.tasks.first(where: { $0.id == id }) else { return }
        if task.isCompleted || task.completedAt != nil {
            engine.clearPlanningInspection()
            isCompletedExpanded = true
            openTaskDetails(task)
            scrollTarget = .completedTask(id)
        } else {
            engine.inspectPlanningTask(id)
            revealTask(id)
        }
    }

    func taskSaved(_ id: UUID) {
        if isTaskInLater(id) {
            engine.clearPlanningInspection()
            laterHighlight = UUID()
            scrollTarget = .later
        } else {
            engine.inspectPlanningTask(id)
            scrollTarget = .task(id)
        }
    }

    func deleteTask(_ task: TaskItem) {
        if task.recurrence != nil {
            repeatingTaskToDelete = task.id
            confirmingTaskDeletion = true
        } else {
            removeTask(task.id)
        }
    }

    func removeTask(_ id: UUID) {
        dismissReminderHighlights()
        engine.deleteTask(id)
    }

    func openTaskDetails(_ task: TaskItem) {
        dismissReminderHighlights()
        dismissRadarInspection()
        taskToEdit.wrappedValue = task
    }

    func completeTask(_ id: UUID) {
        dismissReminderHighlights()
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
            onSaved: taskSaved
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
}
