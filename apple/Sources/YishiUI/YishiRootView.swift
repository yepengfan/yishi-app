import SwiftUI
import YishiCore
#if os(iOS)
import UIKit

enum TimerZoomSource: Hashable {
    case miniBar
    case row(TimerTarget)
}

extension EnvironmentValues {
    @Entry var timerZoomNamespace: Namespace.ID?
}
#endif

/// Top-level navigation is shared across iOS and macOS.
public enum YishiTab: String, CaseIterable, Hashable, Identifiable, Sendable {
    case schedule
    case tasks
    case queue
    case settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .schedule: String(localized: "Schedule", bundle: .module)
        case .tasks: String(localized: "Tasks", bundle: .module)
        case .queue: String(localized: "Queue", bundle: .module)
        case .settings: String(localized: "Settings", bundle: .module)
        }
    }

    #if os(macOS)
    var sidebarDestination: MacSidebarDestination {
        switch self {
        case .schedule: .schedule
        case .tasks: .planning
        case .queue: .queueOverview
        case .settings: .settings
        }
    }
    #endif

    public var systemImage: String {
        switch self {
        case .schedule: "calendar"
        case .tasks: "square.grid.2x2"
        case .queue: "line.3.horizontal.decrease"
        case .settings: "gear"
        }
    }
}

public struct YishiRootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(TaskReminderCoordinator.self) private var reminders: TaskReminderCoordinator?
    @Bindable private var engine: PomodoroEngine
    private let calendarController: CalendarTimelineController?
    private let initialDemoInspectOffsetMinutes: Double?
    private let initialDemoOpenCalendarSheet: Bool
    private let initialDemoOpenQueueDetail: Bool
    private let initialDemoScrollToCandidates: Bool

    @State private var isTimerPresented: Bool
    @State private var questions = TimerQuestions()
    @State private var editingTask: TaskItem?
    @State private var showsCompletedTasks = false
    @State private var scheduleTaskToReveal: UUID?
    @State private var scheduleState: ScheduleScreenState
    @State private var reminderPresentation = PlanningReminderPresentation()
    @State private var unsavedChanges = UnsavedChanges()
    @State private var touchFeedback = TouchFeedback()
    #if os(macOS)
    @Environment(YishiMacWindowNavigation.self) private var macNavigation: YishiMacWindowNavigation?
    #if DEBUG
    @Environment(\.animatesTimerClose) private var animatesTimerClose
    #endif
    @State private var destination: MacSidebarDestination
    #else
    @State private var selectedTab: YishiTab
    @Namespace private var timerZoomNamespace
    @State private var timerZoomSource = TimerZoomSource.miniBar
    #endif

    public init(
        engine: PomodoroEngine,
        calendarController: CalendarTimelineController? = nil,
        initialTab: YishiTab = .tasks,
        initialTimerPresented: Bool = false,
        initialDemoInspectOffsetMinutes: Double? = nil,
        initialDemoOpenCalendarSheet: Bool = false,
        initialDemoOpenQueueDetail: Bool = false,
        initialDemoScrollToCandidates: Bool = false
    ) {
        self.engine = engine
        self.calendarController = calendarController
        self.initialDemoInspectOffsetMinutes = initialDemoInspectOffsetMinutes
        self.initialDemoOpenCalendarSheet = initialDemoOpenCalendarSheet
        self.initialDemoOpenQueueDetail = initialDemoOpenQueueDetail
        self.initialDemoScrollToCandidates = initialDemoScrollToCandidates
        _scheduleState = State(initialValue: ScheduleScreenState(calendarController: calendarController))
        _isTimerPresented = State(initialValue: initialTimerPresented)
        #if os(macOS)
        _destination = State(initialValue: initialTab.sidebarDestination)
        #else
        _selectedTab = State(initialValue: initialTab)
        #endif
    }

    public var body: some View {
        navigator
            #if os(iOS)
            .asksTimerQuestions(questions, engine: engine, isInFront: !isTimerPresented)
            #else
            .asksTimerQuestions(questions, engine: engine)
            #endif
            .tint(YishiPalette.focus)
            .modifier(SavesSessionDraft(engine: engine, state: scheduleState))
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active { engine.tick() }
            }
            .task(id: engine.nextTransitionDate) {
                guard let deadline = engine.nextTransitionDate else { return }
                try? await Task.sleep(for: .seconds(engine.delay(until: deadline)))
                guard !Task.isCancelled else { return }
                engine.tick(at: max(deadline, engine.currentDate))
            }
            .onChange(of: reminders?.requestToOpen, initial: true) { _, id in
                guard let id else { return }
                reminders?.clearOpenRequest()
                unsavedChanges.leave { requestTimer(.task(id)) }
            }
            .onChange(of: reminders?.requestToOpenBreak, initial: true) { _, id in
                guard id != nil else { return }
                reminders?.clearBreakOpenRequest()
                unsavedChanges.leave { reopenTimer() }
            }
            .onChange(of: reminders?.requestToReveal, initial: true) { _, _ in
                guard let reveal = reminders?.takeRevealRequest() else { return }
                unsavedChanges.leave {
                    returnFromTimer(to: .tasks)
                    editingTask = nil
                    engine.clearPlanningInspection()
                    reminderPresentation.pendingReveal = reveal
                }
            }
            .onChange(of: engine.requestedCompletion, initial: true) { _, target in
                guard target != nil else { return }
                unsavedChanges.leave { askToComplete() }
            }
            .onChange(of: engine.presentedTimerTarget) { old, new in
                if old != nil, new == nil, isTimerPresented, engine.timerDraft == nil {
                    collapseTimer()
                }
            }
            #if os(macOS)
            // Closing the window and quitting ask before the changes in the inspector are lost.
            .dismissalConfirmationDialog(windowQuestion.title, shouldPresent: unsavedChanges.hasChanges) {
                windowQuestion.buttons { unsavedChanges.answer($0) }
            } message: {
                windowQuestion.message
            }
            #endif
            .environment(unsavedChanges)
            #if os(iOS)
            .playsTouchFeedback(touchFeedback)
            #endif
            .storageGate(engine: engine) { link in unsavedChanges.leave { handleDeepLink(link) } }
    }

    #if os(iOS)
    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }
    private var showsMiniTimer: Bool { engine.presentedTimerTarget != nil }

    private var navigator: some View {
        tabs
            .tabViewBottomAccessory(isEnabled: showsMiniTimer) { miniTimerZoomSource }
            .tabBarMinimizeBehavior(isPhone && showsMiniTimer ? .onScrollDown : .never)
            .environment(\.timerZoomNamespace, isPhone ? timerZoomNamespace : nil)
            .fullScreenCover(isPresented: $isTimerPresented, onDismiss: engine.discardUnstartedTimer) {
                let timer = focusScreen.asksTimerQuestions(questions, engine: engine, isInFront: isTimerPresented)
                if isPhone {
                    timer.navigationTransition(.zoom(sourceID: timerZoomSource, in: timerZoomNamespace))
                } else {
                    timer
                }
            }
    }

    private var tabs: some View {
        TabView(selection: tabSelection) {
            Tab(YishiTab.schedule.title, systemImage: YishiTab.schedule.systemImage, value: YishiTab.schedule) {
                NavigationStack { schedule }
            }
            Tab(YishiTab.tasks.title, systemImage: YishiTab.tasks.systemImage, value: YishiTab.tasks) {
                NavigationStack { planning }
            }
            Tab(YishiTab.queue.title, systemImage: YishiTab.queue.systemImage, value: YishiTab.queue) {
                NavigationStack { queues }
            }
            Tab(YishiTab.settings.title, systemImage: YishiTab.settings.systemImage, value: YishiTab.settings) {
                SettingsRootView(engine: engine)
            }
        }
    }

    /// The tab bar reports a tap on the selected tab too. Choosing Schedule again returns it to today.
    private var tabSelection: Binding<YishiTab> {
        Binding {
            selectedTab
        } set: { tab in
            if tab == .schedule { scheduleState.chooseSchedule(whileShowing: selectedTab == .schedule) }
            selectedTab = tab
        }
    }

    @ViewBuilder
    private var miniTimerZoomSource: some View {
        if isPhone {
            miniTimer.matchedTransitionSource(id: TimerZoomSource.miniBar, in: timerZoomNamespace)
        } else {
            miniTimer
        }
    }
    #else
    private var navigator: some View {
        macNavigationContent
            .onChange(of: destination) { _, _ in
                editingTask = nil
                showsCompletedTasks = false
                scheduleState.replayedDay = nil
            }
            .onChange(of: isTimerPresented) { _, presented in
                if presented { editingTask = nil }
            }
            .onChange(of: macNavigation?.requestedSettings, initial: true) { _, requested in
                guard requested == true else { return }
                macNavigation?.requestedSettings = false
                unsavedChanges.leave { returnFromTimer(to: .settings) }
            }
            .onChange(of: macNavigation?.requestedPage, initial: true) { _, page in
                guard let page else { return }
                macNavigation?.requestedPage = nil
                unsavedChanges.leave {
                    if page == .schedule, destination == .schedule, !isTimerPresented {
                        chooseAgain(.schedule)
                    } else {
                        returnFromTimer(to: page)
                        if macNavigation?.requestedPageAddsTask == true { macNavigation?.requestedNewTask = true }
                    }
                }
            }
            .onChange(of: macNavigation?.requestedTasks, initial: true) { _, requested in
                guard requested == true else { return }
                macNavigation?.requestedTasks = false
                unsavedChanges.leave {
                    returnFromTimer(to: .tasks)
                    editingTask = nil
                    engine.clearPlanningInspection()
                }
            }
    }

    private var windowQuestion: LeaveEditorQuestion { LeaveEditorQuestion(canSave: unsavedChanges.canSave) }

    private var chosenDestination: Binding<MacSidebarDestination> {
        Binding { destination } set: { chosen in unsavedChanges.leave { destination = chosen } }
    }

    private var macNavigationContent: some View {
        MacSidebarNavigation(
            engine: engine,
            destination: chosenDestination,
            isTimerPresented: isTimerPresented,
            isTaskInspectorPresented: editingTask != nil && destination == .planning && !isTimerPresented,
            onChooseAgain: chooseAgain
        ) {
            if isTimerPresented {
                focusScreen
            } else {
                switch destination {
                case .schedule:
                    NavigationStack { schedule }
                        .inspector(isPresented: scheduleInspectorPresented) {
                            scheduleInspector
                        }
                case .planning:
                    planning
                case .queueOverview:
                    queues
                case .settings:
                    SettingsRootView(engine: engine)
                case .queue(let id):
                    QueueDetailSheet(
                        engine: engine, queueID: id, embedded: true, onLaunchFocus: requestTimer
                    )
                    .id(id)
                }
            }
        }
    }

    /// A second click on the selected row returns Schedule to today, and Tasks from its Completed page.
    private func chooseAgain(_ tab: YishiTab) {
        guard tab == .tasks else { return scheduleState.chooseSchedule(whileShowing: true) }
        if showsCompletedTasks { unsavedChanges.leave { (editingTask, showsCompletedTasks) = (nil, false) } }
    }

    private var scheduleInspector: some View {
        ScheduleScreenView(engine: engine, rendersInspector: true, onOpenTask: openScheduledTask, state: scheduleState)
            .inspectorColumnWidth(min: 250, ideal: 280, max: 380)
            .toolbar {
                if scheduleState.replayedDay == nil {
                    ToolbarSpacer(.flexible)
                    ToolbarItem { ScheduleInspectorButton(isPresented: scheduleInspectorPresented) }
                }
            }
    }

    private var scheduleIsActive: Bool {
        destination == .schedule && !isTimerPresented && scheduleState.replayedDay == nil
    }

    private var scheduleInspectorPresented: Binding<Bool> {
        Binding {
            scheduleIsActive && scheduleState.showsBreakdown
        } set: { presented in
            if scheduleIsActive { scheduleState.showsBreakdown = presented }
        }
    }

    #endif

    private var schedule: some View {
        ScheduleScreenView(engine: engine, rendersInspector: false, onOpenTask: openScheduledTask, state: scheduleState)
    }

    private func openScheduledTask(_ taskID: UUID) {
        scheduleTaskToReveal = taskID
        returnFromTimer(to: .tasks)
    }

    private var planning: some View {
        PlanningScreenView(
            engine: engine,
            calendarController: calendarController,
            initialDemoScrollToCandidates: initialDemoScrollToCandidates,
            editingTask: $editingTask,
            showsCompleted: $showsCompletedTasks,
            onLaunchFocus: requestTimer
        )
        .environment(\.planningReminderPresentation, $reminderPresentation)
        .environment(\.scheduleTaskToReveal, $scheduleTaskToReveal)
    }

    private var queues: some View {
        QueueScreenView(
            engine: engine,
            calendarController: calendarController,
            initialDemoOpenDetail: initialDemoOpenQueueDetail,
            onOpenQueue: openQueue,
            onLaunchFocus: requestTimer
        )
    }

    private var openQueue: ((UUID) -> Void)? {
        #if os(macOS)
        { queueID in unsavedChanges.leave { destination = .queue(queueID) } }
        #else
        nil
        #endif
    }

    private var focusScreen: some View {
        FocusScreenView(
            engine: engine,
            calendarController: calendarController,
            onCollapse: collapseTimer,
            onReturnToPlanning: { returnFromTimer(to: .tasks) },
            onReturnToQueue: { returnFromTimer(to: .queue) },
            initialDemoInspectOffsetMinutes: initialDemoInspectOffsetMinutes,
            initialDemoOpenCalendarSheet: initialDemoOpenCalendarSheet
        )
    }

    #if os(iOS)
    private var miniTimer: some View {
        MiniTimerBar(engine: engine, onOpen: reopenTimer)
    }
    #endif

    private func reopenTimer() {
        if let target = engine.presentedTimerTarget { openTimer(target, fromMiniTimer: true) }
    }

    private func requestTimer(_ target: TimerTarget) {
        unsavedChanges.leave { openTimer(target) }
    }

    private func openTimer(_ target: TimerTarget, fromMiniTimer: Bool = false) {
        showTimer(target, engine.openTimer(for: target), fromMiniTimer: fromMiniTimer)
    }

    private func showTimer(_ target: TimerTarget, _ result: TimerOpenResult, fromMiniTimer: Bool = false) {
        switch result {
        case .opened:
            #if os(iOS)
            if !isTimerPresented {
                timerZoomSource = fromMiniTimer ? .miniBar : .row(target)
            }
            #endif
            isTimerPresented = true
        case .requiresConfirmation:
            questions.askToSwitch(engine, to: target) {
                var result = TimerOpenResult.unavailable
                touchFeedback.press(engine) { result = engine.startTimer(for: target, replacingActive: true) }
                showTimer(target, result)
            }
        case .unavailable:
            break
        }
    }

    private func collapseTimer() {
        #if os(macOS)
        engine.discardUnstartedTimer()
        #if DEBUG
        if animatesTimerClose {
            withAnimation { isTimerPresented = false }
            return
        }
        #endif
        #endif
        isTimerPresented = false
    }

    private func returnFromTimer(to tab: YishiTab) {
        collapseTimer()
        // The detail beside the Completed page goes with it.
        if tab == .tasks, showsCompletedTasks { (editingTask, showsCompletedTasks) = (nil, false) }
        #if os(macOS)
        destination = tab.sidebarDestination
        #else
        selectedTab = tab
        #endif
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "yishi" else { return }
        if url.host == "schedule" {
            scheduleState.showToday()
            returnFromTimer(to: .schedule)
            return
        }
        if url.host == "tasks", let id = UUID(uuidString: url.lastPathComponent) {
            if engine.tasks.contains(where: { $0.id == id && $0.isCompleted }) {
                openScheduledTask(id)
                return
            }
            returnFromTimer(to: .tasks)
            engine.inspectPlanningTask(id)
            return
        }
        #if os(macOS)
        if let linkedDestination = MacSidebarDestination(url: url) {
            collapseTimer()
            destination = linkedDestination
            return
        }
        #endif
        if let target = TimerTarget(deepLinkURL: url) {
            requestTimer(target)
            return
        }
        switch url.host {
        case "focus":
            reopenTimer()
        case "planning", "tasks":
            returnFromTimer(to: .tasks)
        case "queue":
            returnFromTimer(to: .queue)
        default:
            break
        }
    }
}

private extension YishiRootView {
    /// A widget completed the running task after a long overrun. The answer decides what is recorded.
    func askToComplete() {
        guard case .task(let id) = engine.takeRequestedCompletion() else { return }
        scheduleState.detail = nil
        questions.recordedTime.ask(engine, ending: .task(id), namesTask: !isTimerPresented) {
            touchFeedback.press(engine) { engine.completeWidgetTask(id) }
        }
    }
}
