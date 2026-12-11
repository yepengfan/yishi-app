#if os(macOS)
import AppKit
import os
#endif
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
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacCloudNotifications.self) private var cloudNotifications
    #endif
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
        if args.contains("--seed-demo") || Bundle.main.object(forInfoDictionaryKey: "YishiSeedDemo") as? String == "YES" {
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

    private var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Next"
    }

    var body: some Scene {
        #if os(macOS)
        WindowGroup(appName) {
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
                if let sync = launchState.cloudSync {
                    cloudNotifications.start(sync: sync)
                    if scenePhase == .active { await sync.refresh() }
                }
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
        WindowGroup(appName) {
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

#if os(macOS)
@MainActor
private final class MacCloudNotifications: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "com.yepengfan.yishi", category: "CloudSync")
    private weak var sync: CloudFocusSync?
    private var requestedRegistration = false

    func start(sync: CloudFocusSync) {
        self.sync = sync
        guard !requestedRegistration else { return }
        requestedRegistration = true
        NSApplication.shared.registerForRemoteNotifications()
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        logger.info("Mac registered for remote notifications")
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        requestedRegistration = false
        logger.error("Mac remote notification registration failed with code \((error as NSError).code)")
    }

    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        sync?.receiveRemoteNotification(userInfo)
    }
}
#endif
