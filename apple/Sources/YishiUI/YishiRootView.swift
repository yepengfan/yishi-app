import SwiftUI
import YishiCore

/// Top-level navigation is shared across iOS and macOS.
public enum YishiTab: String, CaseIterable, Hashable, Identifiable, Sendable {
    case tasks
    case queue

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .tasks: String(localized: "Tasks", bundle: .module)
        case .queue: String(localized: "Queue", bundle: .module)
        }
    }

    #if os(macOS)
    var sidebarDestination: MacSidebarDestination {
        switch self {
        case .tasks: .planning
        case .queue: .queueOverview
        }
    }
    #endif

    public var systemImage: String {
        switch self {
        case .tasks: "square.grid.2x2"
        case .queue: "line.3.horizontal.decrease"
        }
    }
}

public struct YishiRootView: View {
    @Environment(TaskReminderCoordinator.self) private var reminders: TaskReminderCoordinator?
    @Bindable private var engine: PomodoroEngine
    private let calendarController: CalendarTimelineController?
    private let initialDemoInspectOffsetMinutes: Double?
    private let initialDemoOpenCalendarSheet: Bool
    private let initialDemoOpenQueueDetail: Bool
    private let initialDemoScrollToCandidates: Bool

    @State private var isTimerPresented: Bool
    @State private var switchTarget: TimerTarget?
    @State private var confirmingSwitch = false
    @State private var editingTask: TaskItem?
    #if os(macOS)
    @Environment(YishiMacWindowNavigation.self) private var macNavigation: YishiMacWindowNavigation?
    @State private var destination: MacSidebarDestination
    #else
    @State private var selectedTab: YishiTab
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
        _isTimerPresented = State(initialValue: initialTimerPresented)
        #if os(macOS)
        _destination = State(initialValue: initialTab.sidebarDestination)
        #else
        _selectedTab = State(initialValue: initialTab)
        #endif
    }

    public var body: some View {
        timerSwitchDialog(on: navigator)
            .tint(YishiPalette.focus)
            .onOpenURL(perform: handleDeepLink)
            .onChange(of: reminders?.requestToOpen, initial: true) { _, id in
                guard let id else { return }
                reminders?.clearOpenRequest()
                requestTimer(.task(id))
            }
            .onChange(of: engine.activeTimerTarget) { old, new in
                if old != nil, new == nil, isTimerPresented, engine.phase != .breakTime, engine.timerDraft == nil {
                    collapseTimer()
                }
            }
    }

    private func timerSwitchDialog<Content: View>(on content: Content, inCover: Bool = false) -> some View {
        let presented = Binding {
            #if os(iOS)
            confirmingSwitch && inCover == isTimerPresented
            #else
            confirmingSwitch
            #endif
        } set: { confirmingSwitch = $0 }
        return content
            .confirmationDialog(
                Text("Switch timers?", bundle: .module),
                isPresented: presented,
                titleVisibility: .visible,
                presenting: switchTarget
            ) { target in
                Button(String(localized: "End Session and Switch", bundle: .module)) {
                    switchTarget = nil
                    openTimer(target, replacingActive: true)
                }
                .accessibilityIdentifier("timer-switch-confirm")
                Button(String(localized: "Cancel", bundle: .module)) {
                    switchTarget = nil
                }
                .accessibilityIdentifier("timer-switch-cancel")
            } message: { _ in
                Text("Your time on the current item will be recorded.", bundle: .module)
            }
    }

    #if os(iOS)
    @ViewBuilder
    private var navigator: some View {
        Group {
            if #available(iOS 26.1, *) {
                tabs.tabViewBottomAccessory(isEnabled: engine.activeSession != nil) { miniTimer }
            } else if engine.activeSession != nil {
                tabs.tabViewBottomAccessory { miniTimer }
            } else {
                tabs
            }
        }
        .fullScreenCover(isPresented: $isTimerPresented, onDismiss: engine.discardUnstartedTimer) {
            timerSwitchDialog(on: focusScreen, inCover: true)
                .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { drag in
                    let travelsDown = drag.translation.height > 55
                        && drag.translation.height > abs(drag.translation.width) * 1.6
                    if drag.startLocation.y < 90, travelsDown { collapseTimer() }
                })
        }
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            Tab(YishiTab.tasks.title, systemImage: YishiTab.tasks.systemImage, value: YishiTab.tasks) {
                NavigationStack { planning }
            }
            Tab(YishiTab.queue.title, systemImage: YishiTab.queue.systemImage, value: YishiTab.queue) {
                NavigationStack { queues }
            }
        }
    }
    #else
    private var navigator: some View {
        MacSidebarNavigation(
            engine: engine,
            destination: $destination,
            isTimerPresented: isTimerPresented,
            isTaskInspectorPresented: editingTask != nil && destination == .planning && !isTimerPresented,
            onReturnToTimer: reopenTimer
        ) {
            if isTimerPresented {
                focusScreen
            } else {
                switch destination {
                case .planning:
                    planning
                case .queueOverview:
                    queues
                case .queue(let id):
                    QueueDetailSheet(
                        engine: engine, queueID: id, embedded: true, onLaunchFocus: requestTimer
                    )
                    .id(id)
                }
            }
        }
        .onChange(of: destination) { _, _ in editingTask = nil }
        .onChange(of: isTimerPresented) { _, presented in
            if presented { editingTask = nil }
        }
        .onChange(of: macNavigation?.requestedTasks, initial: true) { _, requested in
            guard requested == true else { return }
            macNavigation?.requestedTasks = false
            returnFromTimer(to: .tasks)
            editingTask = nil
            engine.clearPlanningInspection()
        }
    }
    #endif

    private var planning: some View {
        PlanningScreenView(
            engine: engine,
            calendarController: calendarController,
            initialDemoScrollToCandidates: initialDemoScrollToCandidates,
            editingTask: $editingTask,
            onLaunchFocus: requestTimer
        )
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
        { destination = .queue($0) }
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

    private var miniTimer: some View {
        MiniTimerBar(engine: engine, onOpen: reopenTimer)
    }

    private func reopenTimer() {
        if let active = engine.activeTimerTarget { requestTimer(active) }
    }

    private func requestTimer(_ target: TimerTarget) {
        openTimer(target)
    }

    private func openTimer(_ target: TimerTarget, replacingActive: Bool = false) {
        switch engine.openTimer(for: target, replacingActive: replacingActive) {
        case .opened:
            isTimerPresented = true
        case .requiresConfirmation:
            switchTarget = target
            confirmingSwitch = true
        case .unavailable:
            break
        }
    }

    private func collapseTimer() {
        engine.discardUnstartedTimer()
        isTimerPresented = false
    }

    private func returnFromTimer(to tab: YishiTab) {
        collapseTimer()
        #if os(macOS)
        destination = tab.sidebarDestination
        #else
        selectedTab = tab
        #endif
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "yishi" else { return }
        #if os(macOS)
        if let linkedDestination = MacSidebarDestination(url: url) {
            collapseTimer()
            destination = linkedDestination
            return
        }
        #endif
        switch url.host {
        case "focus":
            reopenTimer()
        case "task-timer":
            if let id = UUID(uuidString: url.lastPathComponent) { requestTimer(.task(id)) }
        case "planning", "tasks":
            returnFromTimer(to: .tasks)
        case "queue":
            returnFromTimer(to: .queue)
        default:
            break
        }
    }
}
