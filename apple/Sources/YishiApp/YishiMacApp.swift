import Foundation
import SwiftUI
import YishiCore
import YishiUI

@main
struct YishiMacApp: App {
    @State private var launchState = Self.makeLaunchState()

    private struct LaunchState {
        let engine: PomodoroEngine
        let calendarController: CalendarTimelineController
        let initialTab: YishiTab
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
            return LaunchState(
                engine: engine,
                calendarController: calendarController,
                initialTab: initialTab,
                demoInspectOffsetMinutes: inspectOffset,
                demoOpenCalendarSheet: openSheet,
                demoOpenQueueDetail: openQueueDetail
            )
        }
        #endif

        return LaunchState(
            engine: PomodoroEngine(),
            calendarController: CalendarTimelineController(),
            initialTab: .focus,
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
            return .focus
        }
        switch raw {
        case "planning", "tasks": return .tasks
        case "queue": return .queue
        default: return .focus
        }
    }
    #endif

    var body: some Scene {
        #if os(macOS)
        WindowGroup(String(localized: "Next", bundle: .module)) {
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialTab: launchState.initialTab,
                initialDemoInspectOffsetMinutes: launchState.demoInspectOffsetMinutes,
                initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet,
                initialDemoOpenQueueDetail: launchState.demoOpenQueueDetail
            )
        }
        .windowToolbarStyle(.unified)
        .commands { SidebarCommands() }
        .defaultSize(width: 840, height: 640)

        MenuBarExtra {
            YishiMenuBarControlsView(engine: launchState.engine)
        } label: {
            YishiMenuBarTimerLabel(engine: launchState.engine)
        }
        #else
        WindowGroup(String(localized: "Next", bundle: .module)) {
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialTab: launchState.initialTab,
                initialDemoInspectOffsetMinutes: launchState.demoInspectOffsetMinutes,
                initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet,
                initialDemoOpenQueueDetail: launchState.demoOpenQueueDetail
            )
        }
        #endif
    }
}
