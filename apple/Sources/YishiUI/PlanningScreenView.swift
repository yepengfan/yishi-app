import SwiftUI
import YishiCore

/// Planning screen combining the label-free 2D quadrant slack radar with the ranked Next list.
public struct PlanningScreenView: View {
    @Environment(TimerQuestions.self) var questions: TimerQuestions?
    @Environment(\.scheduleTaskToReveal) private var scheduleTaskToReveal
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.planningReminderPresentation) private var reminderPresentation
    @Environment(UnsavedChanges.self) private var unsavedChanges: UnsavedChanges?
    @Environment(TouchFeedback.self) private var touchFeedback: TouchFeedback?
    @Bindable private var engine: PomodoroEngine
    private let calendarController: CalendarTimelineController?
    private let overrideNow: Date?
    private let initialDemoScrollToCandidates: Bool
    private let onLaunchFocus: (TimerTarget) -> Void

    @State private var showingNewTaskSheet: Bool = false
    private let externalEditingTask: Binding<TaskItem?>?
    @State private var localEditingTask: TaskItem?
    @State private var inspectingQueueID: UUID?
    @State private var pendingQueueTimer: TimerTarget?
    @AppStorage("planning.laterExpanded") private var isLaterExpanded = false
    @State private var groupingDate: Date
    @State private var scrollTarget: PlanningScrollTarget?
    @State private var taskSelectedInRadar: UUID?
    @State private var laterHighlight: UUID?
    @State private var addedTaskID: UUID?
    private let showsCompleted: Binding<Bool>

    public init(
        engine: PomodoroEngine,
        calendarController: CalendarTimelineController? = nil,
        overrideNow: Date? = nil,
        initialDemoScrollToCandidates: Bool = false,
        editingTask: Binding<TaskItem?>? = nil,
        showsCompleted: Binding<Bool> = .constant(false),
        onLaunchFocus: @escaping (TimerTarget) -> Void
    ) {
        self.engine = engine
        self.calendarController = calendarController
        self.overrideNow = overrideNow
        self.initialDemoScrollToCandidates = initialDemoScrollToCandidates
        self.externalEditingTask = editingTask
        self.showsCompleted = showsCompleted
        self.onLaunchFocus = onLaunchFocus
        _groupingDate = State(initialValue: engine.currentDate)
    }

    public var body: some View {
        stack
        // A Mac reports once that the first page of a new stack disappeared, so this stays outside.
        .onDisappear(perform: dismissReminderHighlights)
        .sheet(isPresented: $showingNewTaskSheet) {
            QuickAddSheet(engine: engine, calendar: groupingCalendar, onSaved: taskAdded)
                .asksTimerQuestionsOverPage(engine: engine)
        }
        #if os(macOS)
        .onNewTaskCommand(perform: startNewTask)
        .onChange(of: currentTaskToEdit?.deadline) { _, _ in showNewDateInEditor() }
        #else
        .sheet(item: taskToEdit) { task in
            taskEditor(task, embedded: false)
                .asksTimerQuestionsOverPage(engine: engine)
        }
        #endif
        .sheet(item: queueSheetBinding, onDismiss: launchPendingQueueTimer) { selection in
            QueueDetailSheet(
                engine: engine,
                queueID: selection.id,
                overrideNow: overrideNow,
                onLaunchFocus: { pendingQueueTimer = $0 }
            )
            .asksTimerQuestionsOverPage(engine: engine)
        }
    }

    /// The sheets stay outside, so they open over the Completed page too.
    @ViewBuilder private var stack: some View {
        #if os(macOS)
        MacTasksStack(
            showsCompleted: completedPresented, task: taskToEdit.wrappedValue, showsEditor: editingTaskPresented,
            tasks: tasksPage, completed: completedPage, editor: { taskEditor($0, embedded: true) }
        )
        #else
        tasksPage.navigationDestination(isPresented: completedPresented) { completedPage }
        #endif
    }

    private var tasksPage: some View {
        TimelineView(.periodic(from: groupingCalendar.startOfDay(for: groupingDate), by: 60)) { _ in
            let now = overrideNow ?? engine.currentDate
            let plan = engine.rankedPlan(at: now)
            let groups = PlanningVisibleTaskGroups(
                engine.planningTaskGroups(for: plan, at: now, calendar: groupingCalendar),
                evaluations: plan
            )
            #if os(macOS)
            // Keep the radar and scrollable task list inside the split view's offered height.
            GeometryReader { viewport in
                planningContent(plan: plan, groups: groups, now: now, width: viewport.size.width)
                    .frame(width: viewport.size.width, height: viewport.size.height)
            }
            #else
            planningContent(plan: plan, groups: groups, now: now)
            #endif
        }
        .contentShape(Rectangle())
        .onTapGesture { dismissRadarInspection() }
        #if os(macOS)
        .background { PlanningRadarDismissShortcut(enabled: engine.inspectedTaskID != nil) { dismissRadarInspection() } }
        #endif
        .background(YishiPalette.canvasBackground.ignoresSafeArea())
        .navigationTitle(YishiTab.tasks.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            #if DEBUG
            PlanningTestClockToolbar()
            #endif
            ToolbarItem(placement: .primaryAction) {
                Button(action: startNewTask) {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(String(localized: "New Task", bundle: .module))
                .accessibilityIdentifier("task-new")
            }
        }
        .onAppear {
            refreshGroupingDate()
            engine.purgeExpiredUndoCompletion(at: overrideNow ?? engine.currentDate)
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { refreshGroupingDate() } }
        .onReceive(CalendarChange.publisher) { _ in refreshGroupingDate() }
        .clearing($laterHighlight, after: 3)
        .clearing($addedTaskID, after: 2.5)
        .task {
            if let calendarController {
                await calendarController.refreshIfNeeded(for: overrideNow ?? engine.currentDate)
            }
        }
    }

    @ViewBuilder
    private func planningContent(
        plan: [PlannedTaskEvaluation],
        groups: PlanningVisibleTaskGroups,
        now: Date,
        width: CGFloat = 0
    ) -> some View {
        let list = taskScrollList(plan: plan, groups: groups, now: now)
        #if os(macOS)
        let padding: CGFloat = 16
        let spacing: CGFloat = 16
        let radarWidth = max(0, width - 2 * padding - spacing) * 0.44
        HStack(alignment: .top, spacing: spacing) {
            if !plan.isEmpty {
                PlanningRadarView(plot: radarPlot(plan: plan, nextID: groups.main.first?.id, now: now, isCompact: false))
                    .frame(width: radarWidth)
                    .frame(maxHeight: .infinity)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("planning-radar")
                    #if DEBUG
                    .anchorPreference(key: PlanningColumnBounds.self, value: .bounds) { [.radar: $0] }
                    #endif
            }

            list
                .safeAreaBar(edge: .top, spacing: 10) { listHeader(groups: groups) }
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
                compactPlanningRadar(plan: plan, nextID: groups.main.first?.id, now: now)

                list.safeAreaBar(edge: .top, spacing: 10) {
                    listHeader(groups: groups)
                        // Rows scroll under the header. The screen's own background keeps them from showing through.
                        .background(YishiPalette.canvasBackground)
                }
            }
        }
        #endif
    }

    #if os(iOS)
    @ViewBuilder
    private func compactPlanningRadar(plan: [PlannedTaskEvaluation], nextID: UUID?, now: Date) -> some View {
        if !plan.isEmpty {
            PlanningPhoneRadar(plot: radarPlot(plan: plan, nextID: nextID, now: now, isCompact: true))
                .padding(EdgeInsets(top: 6, leading: 16, bottom: 0, trailing: 16))
        }
    }
    #endif

    private func radarPlot(
        plan: [PlannedTaskEvaluation], nextID: UUID?, now: Date, isCompact: Bool
    ) -> PlanningRadarPlot {
        PlanningRadarPlot(
            evaluations: plan, nextTaskID: nextID, selectedTaskID: engine.inspectedTaskID, now: now, isCompact: isCompact,
            actions: PlanningRadarActions(
                onSelectTask: selectRadarTask,
                onActivateCallout: revealTask,
                onDismissCallout: { dismissRadarInspection() },
                onClearSelection: { dismissRadarInspection(scrollTo: .top) },
                onCommitImportance: { taskID, newScore in
                    if engine.inspectedTaskID != taskID { taskSelectedInRadar = taskID }
                    withAnimation(.easeInOut(duration: 0.22)) {
                        engine.updateImportance(for: taskID, importanceScore: newScore)
                        engine.inspectPlanningTask(taskID)
                    }
                    revealRadarSelection(taskID)
                }
            )
        )
    }

    private func listHeader(groups: PlanningVisibleTaskGroups) -> some View {
        VStack(spacing: 10) {
            DataNoticeRow(engine: engine)
                #if os(iOS)
                .padding(.horizontal, 16)
                #else
                .padding(.trailing, 4)
                #endif
            PlanningPriorityHeader(
                groups: groups,
                engine: engine,
                onBackToNext: { dismissRadarInspection(scrollTo: .top) }
            )
            #if os(iOS)
            .padding(.horizontal, 20)
            #endif
        }
    }

    private func taskScrollList(
        plan: [PlannedTaskEvaluation],
        groups: PlanningVisibleTaskGroups,
        now: Date
    ) -> some View {
        let onUserInteraction = { dismissRadarInspection() }
        return PlanningTaskScrollView(target: $scrollTarget, onUserInteraction: onUserInteraction) {
            #if os(iOS)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 10) {
                    compactPlanningRadar(plan: plan, nextID: groups.main.first?.id, now: now)
                    listHeader(groups: groups)
                }
                .padding(.bottom, 10)
            }
            #endif
        } rows: {
            PlanningPriorityRows(engine: engine, groups: groups) { evaluation, place, reorder in
                taskRow(for: evaluation, now: now, isNext: evaluation.id == groups.nextID, place: place, reorder: reorder)
            }
            PlanningEmptyTasks(engine: engine, plan: plan) { showingNewTaskSheet = true }?.planningListRow()
        } footer: {
            PlanningQueueCandidateSection(
                engine: engine, calendarController: calendarController, now: now,
                onInspectQueue: { inspectingQueueID = $0 }, onLaunchFocus: onLaunchFocus
            )
            if !groups.later.isEmpty {
                PlanningLaterDisclosure(
                    count: groups.later.count, isExpanded: $isLaterExpanded, isHighlighted: laterHighlight != nil
                ) {
                    ForEach(Array(groups.later.enumerated()), id: \.element.id) { index, evaluation in
                        let place = PlanningRowPlace(index: index, count: groups.later.count)
                        taskRow(for: evaluation, now: now, place: place, isLater: true)
                            .reportsLaterRowPosition(scrollTarget == .laterTask(evaluation.id))
                    }
                }
            }
            if engine.hasCompletedTasks {
                CompletedTasksLink {
                    dismissRadarInspection()
                    completedPresented.wrappedValue = true
                }
                .planningListRow()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The Completed page shows its own.
            if !showsCompleted.wrappedValue {
                UndoPill(engine: engine, page: .tasks, overrideNow: overrideNow, insets: undoInsets)
            }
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
            let isRadarSelection = target == taskSelectedInRadar
            taskSelectedInRadar = nil
            guard scrollTarget == nil, !isRadarSelection, let target else { return }
            revealTask(target)
        }
        .onChange(of: reminderPresentation.wrappedValue.pendingReveal, initial: true) { _, _ in
            guard let reveal = reminderPresentation.wrappedValue.takeReveal() else { return }
            showReminderTasks(reveal, main: groups.main, later: groups.later)
        }
    }

    /// Going to the Completed page or back leaves the editor that a Mac shows beside the page.
    private var completedPresented: Binding<Bool> {
        Binding { showsCompleted.wrappedValue } set: { isPresented in
            unsavedChanges.leave {
                dismissReminderHighlights()
                taskToEdit.wrappedValue = nil
                showsCompleted.wrappedValue = isPresented
            }
        }
    }

    private var completedPage: some View {
        CompletedTasksPage(
            engine: engine,
            onRestore: { id in withAnimation(.easeInOut(duration: 0.2)) { _ = engine.restoreTask(id) } },
            onInspect: { id in engine.tasks.first { $0.id == id }.map(openTaskDetails) },
            onDelete: { id in removeTask(id) { engine.deleteTask(id) } }
        )
    }

    private func taskRow(
        for evaluation: PlannedTaskEvaluation, now: Date, isNext: Bool = false, place: PlanningRowPlace,
        isLater: Bool = false, reorder: PlanningRowReorder = .none
    ) -> some View {
        let moveDay: TaskMoveDay = isLater ? .today : .tomorrow
        return PlanningTaskRow(
            engine: engine, evaluation: evaluation, now: now, isNext: isNext, place: place,
            showsCalendarDate: isLater, moveDay: moveDay, reorder: reorder,
            isHighlighted: evaluation.id == addedTaskID
                || reminderPresentation.wrappedValue.highlightedTaskIDs.contains(evaluation.id),
            onTap: { openTaskDetails(evaluation.task) },
            onComplete: { completeTask(evaluation.id) },
            onLaunchFocus: {
                dismissReminderHighlights()
                onLaunchFocus(.task(evaluation.id))
            },
            onMove: { moveTask(evaluation.id, to: moveDay) },
            // The task page asks and ends a series. A row deletes only the occurrence it shows.
            onDelete: { removeTask(evaluation.id) { engine.deleteTaskOccurrence(evaluation.id) } }
        )
        .id(evaluation.id)
        .planningListRow(spacing: place.isLast ? 8 : 0)
    }
}

private extension PlanningScreenView {
    var undoInsets: EdgeInsets {
        #if os(iOS)
        EdgeInsets(top: 0, leading: 16, bottom: 14, trailing: 16)
        #else
        EdgeInsets(top: 0, leading: 4, bottom: 10, trailing: 4)
        #endif
    }

    var taskToEdit: Binding<TaskItem?> { externalEditingTask ?? $localEditingTask }

    func showReminderTasks(_ reveal: TaskReminderReveal, main: [PlannedTaskEvaluation], later: [PlannedTaskEvaluation]) {
        showingNewTaskSheet = false
        inspectingQueueID = nil
        let visible = Set((main + later).map(\.id))
        let highlighted = Set(reveal.taskIDs)
        if later.contains(where: { highlighted.contains($0.id) }) { isLaterExpanded = true }
        if let first = reveal.taskIDs.first(where: visible.contains) { revealTask(first) }
    }

    func startNewTask() {
        unsavedChanges.leave {
            dismissRadarInspection()
            showingNewTaskSheet = true
        }
    }

    func refreshGroupingDate() {
        groupingDate = engine.currentDate
    }

    private var groupingCalendar: Calendar {
        var groupingCalendar = calendar
        groupingCalendar.timeZone = timeZone
        return groupingCalendar
    }

    func isTaskInLater(_ id: UUID) -> Bool {
        !PlanningTaskGroups(
            tasks: engine.tasks.filter { $0.id == id }, now: overrideNow ?? groupingDate, calendar: calendar, timeZone: timeZone
        ).later.isEmpty
    }

    func selectRadarTask(_ id: UUID) {
        dismissReminderHighlights()
        withAnimation(.easeInOut(duration: 0.18)) {
            engine.toggleRadarTaskInspection(id)
        }
        taskSelectedInRadar = engine.inspectedTaskID
        if let inspected = engine.inspectedTaskID {
            revealRadarSelection(inspected)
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

    /// At accessibility text sizes the radar is part of the list, so scrolling to a row would hide the new callout.
    func revealRadarSelection(_ id: UUID) {
        guard !dynamicTypeSize.isAccessibilitySize || isTaskInLater(id) else { return }
        revealTask(id)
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
            openTaskDetails(task)
        } else {
            engine.inspectPlanningTask(id)
            revealTask(id)
        }
    }

    /// The new row shows itself for a moment and leaves nothing selected.
    func taskAdded(_ id: UUID) {
        showsCompleted.wrappedValue = false
        addedTaskID = id
        revealTask(id)
    }

    func taskSaved(_ id: UUID) {
        // A completed task has no row in Tasks.
        guard engine.tasks.contains(where: { $0.id == id && !$0.isCompleted }) else { return }
        if isTaskInLater(id) {
            engine.clearPlanningInspection()
            laterHighlight = UUID()
            scrollTarget = .later
        } else {
            engine.inspectPlanningTask(id)
            scrollTarget = .task(id)
        }
    }

    func moveTask(_ id: UUID, to day: TaskMoveDay) {
        dismissReminderHighlights()
        dismissRadarInspection()
        withAnimation(.easeInOut(duration: 0.2)) { engine.moveTask(id, to: day, calendar: groupingCalendar) }
    }

    #if os(macOS)
    var currentTaskToEdit: TaskItem? {
        engine.tasks.first { $0.id == taskToEdit.wrappedValue?.id }
    }

    /// The editor beside the list shows a move and its undo. Unsaved changes stay, and saving them keeps the new date.
    func showNewDateInEditor() {
        guard unsavedChanges?.hasChanges != true, let task = currentTaskToEdit else { return }
        taskToEdit.wrappedValue = task
    }
    #endif

    func removeTask(_ id: UUID, delete: () -> Void) {
        dismissReminderHighlights()
        withAnimation(.easeInOut(duration: 0.2), delete)
        if taskToEdit.wrappedValue?.id == id { taskToEdit.wrappedValue = nil }
    }

    func openTaskDetails(_ task: TaskItem) {
        guard task.id != taskToEdit.wrappedValue?.id else { return }
        unsavedChanges.leave {
            dismissReminderHighlights()
            dismissRadarInspection()
            taskToEdit.wrappedValue = task
        }
    }

    func completeTask(_ id: UUID) {
        dismissReminderHighlights()
        questions.askForTime(engine, ending: .task(id)) {
            withAnimation(.easeInOut(duration: 0.2)) {
                touchFeedback.press(engine) { engine.completeTask(id) }
            }
        }
    }

    var editingTaskPresented: Binding<Bool> {
        Binding(get: { taskToEdit.wrappedValue != nil }, set: { isPresented in
            if !isPresented { unsavedChanges.leave { taskToEdit.wrappedValue = nil } }
        })
    }

    func taskEditor(_ task: TaskItem, embedded: Bool) -> some View {
        NewTaskSheet(
            engine: engine, editingTask: task, embedded: embedded,
            onClose: { if taskToEdit.wrappedValue?.id == task.id { taskToEdit.wrappedValue = nil } }, onSaved: taskSaved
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
