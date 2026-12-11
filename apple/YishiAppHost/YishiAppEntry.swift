import Foundation
import SwiftUI
import YishiCore
import YishiLiveActivity
import YishiSync
import YishiUI

@main
struct YishiAppEntry: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var launchState = Self.makeLaunchState()
    #if os(iOS) && canImport(ActivityKit)
    private let liveActivityCoordinator = ActivityKitFocusCoordinator()
    #endif

    private struct LaunchState {
        let engine: PomodoroEngine
        let calendarController: CalendarTimelineController
        var cloudSync: CloudFocusSync?
        let initialTab: YishiTab
        let demoInspectOffsetMinutes: Double?
        let demoOpenCalendarSheet: Bool
        let demoOpenQueueDetail: Bool
        let demoScrollToCandidates: Bool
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
               let reading = engine.queues.first(where: { $0.name == "读书" }) ?? engine.queues.first {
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
            let scrollToCandidates = args.contains("--demo-scroll-candidates")
            let initialTab = Self.parseDemoTab(from: args)
            return LaunchState(
                engine: engine,
                calendarController: calendarController,
                initialTab: initialTab,
                demoInspectOffsetMinutes: inspectOffset,
                demoOpenCalendarSheet: openSheet,
                demoOpenQueueDetail: openQueueDetail,
                demoScrollToCandidates: scrollToCandidates
            )
        }
        #endif

        let isolateDemo = ProcessInfo.processInfo.arguments.contains("--seed-demo")
        let sync = isolateDemo ? nil : CloudFocusSync.connect()
        let local: any FocusStoreProtocol = isolateDemo ? InMemoryFocusStore() : CloudFocusSync.localStore()
        return LaunchState(
            engine: sync?.focus ?? PomodoroEngine(store: local),
            calendarController: CalendarTimelineController(),
            cloudSync: sync,
            initialTab: .focus,
            demoInspectOffsetMinutes: nil,
            demoOpenCalendarSheet: false,
            demoOpenQueueDetail: false,
            demoScrollToCandidates: false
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
        WindowGroup("Next - 一事") {
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialTab: launchState.initialTab,
                initialDemoInspectOffsetMinutes: launchState.demoInspectOffsetMinutes,
                initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet,
                initialDemoOpenQueueDetail: launchState.demoOpenQueueDetail,
                initialDemoScrollToCandidates: launchState.demoScrollToCandidates
            )
            .task(id: scenePhase) {
                if scenePhase == .active { await launchState.cloudSync?.refresh() }
            }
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
        WindowGroup("Next - 一事") {
            #if os(iOS) && canImport(ActivityKit)
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialTab: launchState.initialTab,
                initialDemoInspectOffsetMinutes: launchState.demoInspectOffsetMinutes,
                initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet,
                initialDemoOpenQueueDetail: launchState.demoOpenQueueDetail,
                initialDemoScrollToCandidates: launchState.demoScrollToCandidates
            )
            .syncFocusLiveActivity(engine: launchState.engine, coordinator: liveActivityCoordinator)
            .task(id: scenePhase) {
                if scenePhase == .active { await launchState.cloudSync?.refresh() }
            }
            #else
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialTab: launchState.initialTab,
                initialDemoInspectOffsetMinutes: launchState.demoInspectOffsetMinutes,
                initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet,
                initialDemoOpenQueueDetail: launchState.demoOpenQueueDetail,
                initialDemoScrollToCandidates: launchState.demoScrollToCandidates
            )
            .task(id: scenePhase) {
                if scenePhase == .active { await launchState.cloudSync?.refresh() }
            }
            #endif
        }
        #endif
    }
}
