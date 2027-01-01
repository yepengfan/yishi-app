import SwiftUI
import YishiCore

/// Planning screen combining the label-free 2D quadrant slack radar with the ranked Next list.
public struct PlanningScreenView: View {
    @Environment(TimerQuestions.self) var questions: TimerQuestions?
    @Environment(\.taskToReveal) private var taskToReveal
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
    @State private var groupingDate: Date
    @State private var scrollTarget: PlanningScrollTarget?
    @State private var taskSelectedInRadar: UUID?
    /// Lights up the row that opens the Later page.
    @State private var laterHighlight: UUID?
    @State private var laterReveal: TaskReveal?
    @State private var addedTaskID: UUID?
    private let subpage: Binding<TasksSubpage?>

    public init(
        engine: PomodoroEngine,
        calendarController: CalendarTimelineController? = nil,
        overrideNow: Date? = nil,
        initialDemoScrollToCandidates: Bool = false,
        editingTask: Binding<TaskItem?>? = nil,
        subpage: Binding<TasksSubpage?> = .constant(nil),
        onLaunchFocus: @escaping (TimerTarget) -> Void
    ) {
        self.engine = engine
        self.calendarController = calendarController
        self.overrideNow = overrideNow
        self.initialDemoScrollToCandidates = initialDemoScrollToCandidates
        self.externalEditingTask = editingTask
        self.subpage = subpage
        self.onLaunchFocus = onLaunchFocus
        _groupingDate = State(initialValue: engine.currentDate)
    }

    public var body: some View {
        stack
        // A Mac reports once that the first page of a new stack disappeared, so this stays outside.
        .onDisappear(perform: dismissReminderHighlights)
        // These stay outside too. They may have to open or close the page over the list.
        .onAppear {
            if initialDemoScrollToCandidates {
                scrollTarget = .candidates
            } else if let id = engine.inspectedTaskID {
                revealTask(id)
            }
        }
        // An app that comes back from the background calls these twice, so they read what is still waiting.
        .onChange(of: taskToReveal?.wrappedValue, initial: true) { _, _ in
            guard let id = taskToReveal?.wrappedValue else { return }
            taskToReveal?.wrappedValue = nil
            showTask(id)
        }
        .onChange(of: reminderPresentation.wrappedValue.pendingReveal, initial: true) { _, _ in
            if let reveal = reminderPresentation.wrappedValue.pendingReveal { showReminderTasks(reveal.taskIDs) }
        }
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

    /// The sheets stay outside, so they open over the Later and the Completed page too.
    @ViewBuilder private var stack: some View {
        #if os(macOS)
        MacTasksStack(
            showsSubpage: subpagePresented, task: taskToEdit.wrappedValue, showsEditor: editingTaskPresented,
            tasks: tasksPage, subpage: openSubpage, editor: { taskEditor($0, embedded: true) }
        )
        #else
        tasksPage.navigationDestination(isPresented: subpagePresented) { openSubpage }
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
            PlanningRadarView(plot: radarPlot(plan: plan, nextID: groups.main.first?.id, now: now, isCompact: false))
                .frame(width: radarWidth)
                .frame(maxHeight: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("planning-radar")
                #if DEBUG
                .anchorPreference(key: PlanningColumnBounds.self, value: .bounds) { [.radar: $0] }
                #endif

            list
                .safeAreaBar(edge: .top, spacing: 10) { listHeader(groups) }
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
                    listHeader(groups)
                        // Rows scroll under the header. The screen's own background keeps them from showing through.
                        .background(YishiPalette.canvasBackground)
                }
            }
        }
        #endif
    }

    #if os(iOS)
    private func compactPlanningRadar(plan: [PlannedTaskEvaluation], nextID: UUID?, now: Date) -> some View {
        PlanningPhoneRadar(plot: radarPlot(plan: plan, nextID: nextID, now: now, isCompact: true))
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }
    #endif

    private func radarPlot(
        plan: [PlannedTaskEvaluation], nextID: UUID?, now: Date, isCompact: Bool
    ) -> PlanningRadarPlot {
        PlanningRadarPlot(
            evaluations: plan, nextTaskID: nextID, selectedTaskID: engine.inspectedTaskID, now: now, isCompact: isCompact,
            actions: PlanningRadarActions(
                onSelectTask: selectRadarTask,
                onActivateCallout: openRadarTask,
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

    private func listHeader(_ groups: PlanningVisibleTaskGroups) -> some View {
        PlanningListHeader(engine: engine, groups: groups) { dismissRadarInspection(scrollTo: .top) }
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
                    listHeader(groups)
                }
                .padding(.bottom, 10)
            }
            #endif
        } rows: {
            PlanningPriorityRows(engine: engine, groups: groups) { evaluation, place, reorder in
                taskRow(for: evaluation, now: now, isNext: evaluation.id == groups.nextID, place: place, reorder: reorder)
                    .id(evaluation.id)
                    .planningListRow(spacing: place.isLast ? 8 : 0)
            }
            if plan.isEmpty { PlanningEmptyTasks { showingNewTaskSheet = true }.planningListRow() }
        } footer: {
            PlanningQueueCandidateSection(
                engine: engine, calendarController: calendarController, now: now,
                onInspectQueue: { inspectingQueueID = $0 }, onLaunchFocus: onLaunchFocus
            )
            TasksSubpageLinks(
                laterCount: groups.later.count, hasCompletedTasks: engine.hasCompletedTasks,
                isLaterHighlighted: laterHighlight != nil
            ) { page in
                // The tasks of a reminder that are due later are still lit there.
                let marked = reminderPresentation.wrappedValue.highlightedTaskIDs
                open(page, showing: page == .later ? groups.later.map(\.id).filter(marked.contains) : [])
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The Later and the Completed page show their own.
            if subpage.wrappedValue == nil {
                UndoPill(engine: engine, page: .tasks, overrideNow: overrideNow, insets: UndoPill.taskListInsets)
            }
        }
        .onChange(of: engine.inspectedTaskID) { _, target in
            let isRadarSelection = target == taskSelectedInRadar
            taskSelectedInRadar = nil
            guard scrollTarget == nil, !isRadarSelection, let target else { return }
            revealTask(target)
        }
    }

    private var subpagePresented: Binding<Bool> {
        Binding { subpage.wrappedValue != nil } set: { if !$0 { open(nil) } }
    }

    private var openSubpage: some View {
        TasksSubpageFrame(page: subpage.wrappedValue, engine: engine, content: content)
    }

    @ViewBuilder
    private func content(of page: TasksSubpage, search: Binding<TaskSearch>) -> some View {
        switch page {
        case .later:
            TaskDaysPage(
                page: .later, engine: engine, search: search, reveal: laterReveal, days: engine.laterTaskDays
            ) { task, place, now, _ in
                taskRow(for: task, now: now, place: place, isLater: true)
            }
            .clearing($laterReveal, after: 3)
        case .completed:
            CompletedTasksPage(
                engine: engine,
                search: search,
                onRestore: { id in withAnimation(.easeInOut(duration: 0.2)) { _ = engine.restoreTask(id) } },
                onInspect: { id in engine.tasks.first { $0.id == id }.map(openTaskDetails) },
                onDelete: { id in removeTask(id) { engine.deleteTask(id) } }
            )
        }
    }

    private func taskRow(
        for evaluation: PlannedTaskEvaluation, now: Date, isNext: Bool = false, place: PlanningRowPlace,
        isLater: Bool = false, reorder: PlanningRowReorder = .none
    ) -> some View {
        let moveDay: TaskMoveDay = isLater ? .today : .tomorrow
        return PlanningTaskRow(
            engine: engine, evaluation: evaluation, now: now, isNext: isNext, place: place,
            showsDay: !isLater, moveDay: moveDay, reorder: reorder,
            isHighlighted: evaluation.id == addedTaskID || laterReveal?.taskIDs.contains(evaluation.id) == true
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
    }
}

private extension PlanningScreenView {
    var taskToEdit: Binding<TaskItem?> { externalEditingTask ?? $localEditingTask }

    /// Opens or closes a page over Tasks. The editor that a Mac shows beside a page belongs to it and goes with it.
    func open(_ page: TasksSubpage?, showing ids: [UUID] = []) {
        unsavedChanges.leave {
            dismissReminderHighlights()
            dismissRadarInspection()
            taskToEdit.wrappedValue = nil
            laterReveal = ids.isEmpty ? nil : TaskReveal(taskIDs: ids)
            subpage.wrappedValue = page
        }
    }

    /// Shows the tasks of a reminder where they stand. When some are for today, Tasks shows those, and the row that
    /// opens the Later page lights up for the others.
    func showReminderTasks(_ ids: [UUID]) {
        showingNewTaskSheet = false
        inspectingQueueID = nil
        let later = ids.filter(isTaskInLater)
        let first = ids.first { id in !later.contains(id) && engine.incompleteTasks.contains { $0.id == id } }
        let opensLater = first == nil && !later.isEmpty
        open(opensLater ? .later : nil, showing: opensLater ? later : [])
        _ = reminderPresentation.wrappedValue.takeReveal()
        guard let first else { return dismissReminderHighlights() }
        revealTask(first)
        if !later.isEmpty { laterHighlight = UUID() }
    }

    /// Shows one task from Schedule or a link.
    func showTask(_ id: UUID) {
        showingNewTaskSheet = false
        inspectingQueueID = nil
        guard !isTaskInLater(id) else { return open(.later, showing: [id]) }
        if subpage.wrappedValue != nil { open(nil) }
        engine.inspectPlanningTask(id)
        if engine.inspectedTaskID != nil {
            revealTask(id)
        } else if let completed = engine.tasks.first(where: { $0.id == id }) {
            openTaskDetails(completed)
        }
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
        engine.isTaskInLater(id, at: overrideNow ?? engine.currentDate, calendar: groupingCalendar)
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

    /// A tap on the name in the radar. A name that hides dots goes away, unless the task has its row on the Later page.
    func openRadarTask(_ id: UUID, hidesDots: Bool) {
        if isTaskInLater(id) {
            open(.later, showing: [id])
        } else if hidesDots {
            dismissRadarInspection()
        } else {
            revealTask(id)
        }
    }

    func dismissRadarInspection(scrollTo destination: PlanningScrollTarget? = nil) {
        if let destination { scrollTarget = destination }
        guard engine.inspectedTaskID != nil else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            engine.clearPlanningInspection()
        }
    }

    func dismissReminderHighlights() {
        guard !reminderPresentation.wrappedValue.highlightedTaskIDs.isEmpty else { return }
        reminderPresentation.wrappedValue.dismissHighlights()
    }

    /// At accessibility text sizes the radar is part of the list, so scrolling to a row would hide the new callout.
    func revealRadarSelection(_ id: UUID) {
        guard !dynamicTypeSize.isAccessibilitySize else { return }
        revealTask(id)
    }

    /// Scrolls to the row of a task. A later task has its row on the Later page, and nothing opens that page by itself.
    func revealTask(_ id: UUID) {
        guard isTaskInLater(id) else { return scrollTarget = .task(id) }
        guard subpage.wrappedValue == .later else { return }
        engine.clearPlanningInspection()
        laterReveal = TaskReveal(taskIDs: [id])
    }

    func revealLaterLink() {
        laterHighlight = UUID()
        scrollTarget = .later
    }

    /// The new row shows itself for a moment and leaves nothing selected.
    func taskAdded(_ id: UUID) {
        subpage.wrappedValue = nil
        guard !isTaskInLater(id) else { return revealLaterLink() }
        addedTaskID = id
        revealTask(id)
    }

    func taskSaved(_ id: UUID) {
        // A completed task has no row in Tasks.
        guard engine.tasks.contains(where: { $0.id == id && !$0.isCompleted }) else { return }
        switch (isTaskInLater(id), subpage.wrappedValue) {
        case (true, .later):
            revealTask(id)
        case (true, _):
            engine.clearPlanningInspection()
            revealLaterLink()
        case (false, nil):
            engine.inspectPlanningTask(id)
            scrollTarget = .task(id)
        case (false, _):
            // The row leaves the page, and Tasks keeps its place below.
            break
        }
    }

    func moveTask(_ id: UUID, to day: TaskMoveDay) {
        dismissReminderHighlights()
        dismissRadarInspection()
        withAnimation(.easeInOut(duration: 0.2)) { engine.moveTask(id, to: day, calendar: groupingCalendar) }
        // The list stays where it is, so the row of the Later page lights up only where it stands.
        if day == .tomorrow { laterHighlight = UUID() }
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
