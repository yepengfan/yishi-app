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
        case .focus: "专注"
        case .tasks: "规划"
        case .queue: "队列"
        }
    }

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
    private let initialDemoExpandedOffsetMinutes: Double?
    private let initialDemoOpenCalendarSheet: Bool
    @State private var selectedTab: YishiTab

    public init(
        engine: PomodoroEngine,
        calendarController: CalendarTimelineController? = nil,
        initialTab: YishiTab = .focus,
        initialDemoExpandedOffsetMinutes: Double? = nil,
        initialDemoOpenCalendarSheet: Bool = false
    ) {
        self.engine = engine
        self.calendarController = calendarController
        self.initialDemoExpandedOffsetMinutes = initialDemoExpandedOffsetMinutes
        self.initialDemoOpenCalendarSheet = initialDemoOpenCalendarSheet
        _selectedTab = State(initialValue: initialTab)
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
                    initialDemoExpandedOffsetMinutes: initialDemoExpandedOffsetMinutes,
                    initialDemoOpenCalendarSheet: initialDemoOpenCalendarSheet
                )
            }

            Tab(YishiTab.tasks.title, systemImage: YishiTab.tasks.systemImage, value: YishiTab.tasks) {
                NavigationStack {
                    PlanningScreenView(engine: engine) {
                        selectedTab = .focus
                    }
                }
            }

            Tab(YishiTab.queue.title, systemImage: YishiTab.queue.systemImage, value: YishiTab.queue) {
                NavigationStack {
                    QueuePlaceholderView()
                }
            }
        }
        .tint(YishiPalette.focus)
        .onOpenURL(perform: handleDeepLink)
        #else
        Group {
            switch selectedTab {
            case .focus:
                FocusScreenView(
                    engine: engine,
                    calendarController: calendarController,
                    onReturnToPlanning: {
                        selectedTab = .tasks
                    },
                    initialDemoExpandedOffsetMinutes: initialDemoExpandedOffsetMinutes,
                    initialDemoOpenCalendarSheet: initialDemoOpenCalendarSheet
                )
            case .tasks:
                NavigationStack {
                    PlanningScreenView(engine: engine) {
                        selectedTab = .focus
                    }
                }
            case .queue:
                NavigationStack {
                    QueuePlaceholderView()
                }
            }
        }
        .frame(minWidth: 720, idealWidth: 840, minHeight: 580, idealHeight: 640)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $selectedTab) {
                    ForEach(YishiTab.allCases) { tab in
                        Label(tab.title, systemImage: tab.systemImage)
                            .tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 210)
                .accessibilityLabel("Navigation")
            }
        }
        .tint(YishiPalette.focus)
        .onOpenURL(perform: handleDeepLink)
        #endif
    }

    private func handleDeepLink(_ url: URL) {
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
    }
}
