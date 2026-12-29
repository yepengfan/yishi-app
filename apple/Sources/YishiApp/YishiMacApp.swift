import Foundation
import SwiftUI
import YishiCore
import YishiReplayRoom
import YishiSync
import YishiUI

@main
struct YishiMacApp: App {
    @State private var launchState = Self.makeLaunchState()
    #if os(macOS)
    @State private var macNavigation = YishiMacWindowNavigation()
    #endif

    private struct LaunchState {
        let engine: PomodoroEngine
        var settingsSync: FocusSettingsSync?
        let calendarController: CalendarTimelineController
        let initialTab: YishiTab
        let initialTimerPresented: Bool
        let demoInspectOffsetMinutes: Double?
        let demoOpenCalendarSheet: Bool
        let demoOpenQueueDetail: Bool
    }

    private static func makeLaunchState() -> LaunchState {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--seed-demo") {
            let now = Date()
            var snapshot = FocusSeedData.makeInitialSnapshot(now: now)
            if let presetArg = args.first(where: { $0.hasPrefix("--demo-preset=") }),
               let minutes = Int(presetArg.replacingOccurrences(of: "--demo-preset=", with: "")) {
                snapshot.selectedPresetMinutes = PomodoroEngine.clampedFocusDurationMinutes(minutes)
            }
            let demoStore = InMemoryFocusStore(initialSnapshot: snapshot)
            let engine = PomodoroEngine(store: demoStore)
            if args.contains("--demo-focus-queue"),
               let reading = engine.queues.first(where: { $0.id == DebugQueueSeedData.readingQueueID }) ?? engine.queues.first {
                engine.launchFocus(onQueueID: reading.id)
            }
            let calendarController = CalendarTimelineController(
                providers: [DebugCalendarProvider(anchorNow: now)],
                isDemoMode: true
            )
            let inspectOffset: Double? = args
                .first(where: { $0.hasPrefix("--demo-ribbon-offset-minutes=") })
                .flatMap {
                    Double($0.replacingOccurrences(of: "--demo-ribbon-offset-minutes=", with: ""))
                }
            let openSheet = args.contains("--demo-calendar-sheet")
            let openQueueDetail = args.contains("--demo-open-queue-detail")
            let initialTab = Self.parseDemoTab(from: args)
            let showTimer = args.contains("--demo-focus-queue") || args.contains("--demo-tab=focus")
                || openSheet || inspectOffset != nil
            if showTimer, engine.activeSession == nil, let task = engine.selectedTask {
                engine.openTimer(for: .task(task.id))
                if args.contains(where: { $0.hasPrefix("--demo-preset=") }) {
                    engine.selectDuration(minutes: snapshot.selectedPresetMinutes)
                }
            }
            return LaunchState(
                engine: engine,
                calendarController: calendarController,
                initialTab: initialTab,
                initialTimerPresented: showTimer && (engine.timerDraft != nil || engine.activeSession != nil),
                demoInspectOffsetMinutes: inspectOffset,
                demoOpenCalendarSheet: openSheet,
                demoOpenQueueDetail: openQueueDetail
            )
        }
        #endif

        let engine = PomodoroEngine()
        let settingsSync = FocusSettingsSync()
        settingsSync.attach(to: engine)
        return LaunchState(
            engine: engine,
            settingsSync: settingsSync,
            calendarController: CalendarTimelineController(),
            initialTab: .tasks,
            initialTimerPresented: false,
            demoInspectOffsetMinutes: nil,
            demoOpenCalendarSheet: false,
            demoOpenQueueDetail: false
        )
    }

    #if DEBUG
    private static func parseDemoTab(from args: [String]) -> YishiTab {
        guard let raw = args
            .first(where: { $0.hasPrefix("--demo-tab=") })?
            .replacingOccurrences(of: "--demo-tab=", with: "")
            .lowercased() else {
            return .tasks
        }
        switch raw {
        case "planning", "tasks": return .tasks
        case "queue": return .queue
        default: return .tasks
        }
    }
    #endif

    var body: some Scene {
        #if os(macOS)
        Window(String(localized: "Next", bundle: .module), id: YishiMacWindowNavigation.windowID) {
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialTab: launchState.initialTab,
                initialTimerPresented: launchState.initialTimerPresented,
                initialDemoInspectOffsetMinutes: launchState.demoInspectOffsetMinutes,
                initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet,
                initialDemoOpenQueueDetail: launchState.demoOpenQueueDetail
            )
            .environment(macNavigation)
            .dayReplayRoom()
        }
        .windowToolbarStyle(.unified)
        .defaultLaunchBehavior(.presented)
        .commands {
            SidebarCommands()
            InspectorCommands()
            ScheduleCommands()
            YishiNavigationCommands(navigation: macNavigation)
            YishiSettingsCommands(navigation: macNavigation)
        }
        .defaultSize(width: 840, height: 640)
        .windowResizability(.contentMinSize)

        YishiMenuBar(engine: launchState.engine, navigation: macNavigation)
        #else
        WindowGroup(String(localized: "Next", bundle: .module)) {
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialTab: launchState.initialTab,
                initialTimerPresented: launchState.initialTimerPresented,
                initialDemoInspectOffsetMinutes: launchState.demoInspectOffsetMinutes,
                initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet,
                initialDemoOpenQueueDetail: launchState.demoOpenQueueDetail
            )
            .dayReplayRoom()
        }
        #endif
    }
}
