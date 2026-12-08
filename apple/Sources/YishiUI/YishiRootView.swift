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
        case .focus: "Focus"
        case .tasks: "Tasks"
        case .queue: "Queue"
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
    @State private var selectedTab: YishiTab = .focus

    public init(engine: PomodoroEngine) {
        self.engine = engine
    }

    public var body: some View {
        #if os(iOS)
        TabView(selection: $selectedTab) {
            Tab(YishiTab.focus.title, systemImage: YishiTab.focus.systemImage, value: YishiTab.focus) {
                FocusScreenView(engine: engine)
            }

            Tab(YishiTab.tasks.title, systemImage: YishiTab.tasks.systemImage, value: YishiTab.tasks) {
                NavigationStack {
                    TasksListView(engine: engine) {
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
        .onOpenURL { url in
            if url.scheme == "yishi" && url.host == "focus" {
                selectedTab = .focus
            }
        }
        #else
        Group {
            switch selectedTab {
            case .focus:
                FocusScreenView(engine: engine)
            case .tasks:
                NavigationStack {
                    TasksListView(engine: engine) {
                        selectedTab = .focus
                    }
                }
            case .queue:
                NavigationStack {
                    QueuePlaceholderView()
                }
            }
        }
        .frame(minWidth: 420, idealWidth: 460, minHeight: 580, idealHeight: 620)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $selectedTab) {
                    ForEach(YishiTab.allCases) { tab in
                        Label(tab.title, systemImage: tab.systemImage)
                            .labelStyle(.iconOnly)
                            .tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 156)
                .accessibilityLabel("Navigation")
            }
        }
        .tint(YishiPalette.focus)
        #endif
    }
}
