import SwiftUI
import YishiCore

/// Top-level navigation tabs shared across iOS and macOS.
public enum YishiTab: String, CaseIterable, Hashable, Identifiable, Sendable {
    case focus
    case tasks
    case queue

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .focus: String(localized: "Focus", bundle: .module)
        case .tasks: String(localized: "Plan", bundle: .module)
        case .queue: String(localized: "Queues", bundle: .module)
        }
    }

    #if os(macOS)
    var sidebarDestination: MacSidebarDestination {
        switch self {
        case .focus: .focus
        case .tasks: .planning
        case .queue: .queueOverview
        }
    }
    #endif

    public var systemImage: String {
        switch self {
        case .focus: "timer"
        case .tasks: "square.grid.2x2"
        case .queue: "line.3.horizontal.decrease"
        }
    }
}

/// Multiplatform root view adopting native iOS 26+ Liquid Glass TabView and macOS unified toolbar.
public struct YishiRootView: View {
    @Bindable private var engine: PomodoroEngine
    private let calendarController: CalendarTimelineController?
    private let initialDemoInspectOffsetMinutes: Double?
    private let initialDemoOpenCalendarSheet: Bool
    private let initialDemoOpenQueueDetail: Bool
    private let initialDemoScrollToCandidates: Bool
    #if os(macOS)
    @State private var destination: MacSidebarDestination
    #else
    @State private var selectedTab: YishiTab
    #endif

    public init(
        engine: PomodoroEngine,
        calendarController: CalendarTimelineController? = nil,
        initialTab: YishiTab = .focus,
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
        #if os(macOS)
        _destination = State(initialValue: initialTab.sidebarDestination)
        #else
        _selectedTab = State(initialValue: initialTab)
        #endif
    }

    public var body: some View {
        #if os(iOS)
        TabView(selection: $selectedTab) {
            Tab(YishiTab.focus.title, systemImage: YishiTab.focus.systemImage, value: YishiTab.focus) {
                FocusScreenView(
                    engine: engine,
                    calendarController: calendarController,
                    onReturnToPlanning: {
                        selectedTab = .tasks
                    },
                    onReturnToQueue: {
                        selectedTab = .queue
                    },
                    initialDemoInspectOffsetMinutes: initialDemoInspectOffsetMinutes,
                    initialDemoOpenCalendarSheet: initialDemoOpenCalendarSheet
                )
            }

            Tab(YishiTab.tasks.title, systemImage: YishiTab.tasks.systemImage, value: YishiTab.tasks) {
                NavigationStack {
                    PlanningScreenView(
                        engine: engine,
                        calendarController: calendarController,
                        initialDemoScrollToCandidates: initialDemoScrollToCandidates
                    ) {
                        selectedTab = .focus
                    }
                }
            }

            Tab(YishiTab.queue.title, systemImage: YishiTab.queue.systemImage, value: YishiTab.queue) {
                NavigationStack {
                    QueueScreenView(
                        engine: engine,
                        calendarController: calendarController,
                        initialDemoOpenDetail: initialDemoOpenQueueDetail
                    ) {
                        selectedTab = .focus
                    }
                }
            }
        }
        .tint(YishiPalette.focus)
        .onOpenURL(perform: handleDeepLink)
        #else
        MacSidebarNavigation(engine: engine, destination: $destination) {
            switch destination {
            case .focus:
                FocusScreenView(
                    engine: engine,
                    calendarController: calendarController,
                    onReturnToPlanning: {
                        destination = .planning
                    },
                    onReturnToQueue: {
                        destination = .queueOverview
                    },
                    initialDemoInspectOffsetMinutes: initialDemoInspectOffsetMinutes,
                    initialDemoOpenCalendarSheet: initialDemoOpenCalendarSheet
                )
            case .planning:
                PlanningScreenView(
                    engine: engine,
                    calendarController: calendarController,
                    initialDemoScrollToCandidates: initialDemoScrollToCandidates
                ) {
                    destination = .focus
                }
            case .queueOverview, .queue:
                QueueScreenView(
                    engine: engine,
                    calendarController: calendarController,
                    initialDemoOpenDetail: initialDemoOpenQueueDetail,
                    onOpenQueue: { destination = .queue($0) },
                    onLaunchFocus: { destination = .focus }
                )
            }
        }
        .frame(minWidth: 720, idealWidth: 840, minHeight: 580, idealHeight: 640)
        .tint(YishiPalette.focus)
        .onOpenURL(perform: handleDeepLink)
        #endif
    }

    private func handleDeepLink(_ url: URL) {
        #if os(macOS)
        if let linkedDestination = MacSidebarDestination(url: url) {
            destination = linkedDestination
        }
        #else
        guard url.scheme == "yishi" else { return }
        switch url.host {
        case "focus":
            selectedTab = .focus
        case "planning", "tasks":
            selectedTab = .tasks
        case "queue":
            selectedTab = .queue
        default:
            break
        }
        #endif
    }
}
