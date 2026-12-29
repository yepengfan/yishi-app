#if os(macOS)
import AppKit
import os
#if DEBUG
import UserNotifications
#endif
#endif
import Foundation
import SwiftUI
#if DEBUG && os(iOS) && targetEnvironment(simulator)
import UIKit
#endif
import YishiCore
import YishiLiveActivity
import YishiReplayRoom
import YishiSync
import YishiUI

@main
struct YishiAppEntry: App {
    @Environment(\.scenePhase) private var scenePhase
    private let launchState: LaunchState
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacCloudNotifications.self) private var cloudNotifications
    @State private var macNavigation = YishiMacWindowNavigation()
    private let macUITestDefaults: UserDefaults?
    #endif
    #if os(iOS) && canImport(ActivityKit)
    private let liveActivityCoordinator: any FocusLiveActivityCoordinating
    private var timerCloseRefresh: TimerCloseRefresh {
        TimerCloseRefresh(engine: launchState.engine, liveActivity: liveActivityCoordinator)
    }
    #endif

    init() {
        #if DEBUG && os(iOS) && targetEnvironment(simulator)
        if Self.disablesDemoAnimations { UIView.setAnimationsEnabled(false) }
        YishiStorageSupport.installTestStore()
        #endif
        launchState = Self.makeLaunchState()
        #if os(iOS) && canImport(ActivityKit)
        liveActivityCoordinator = YishiWidgetIntegration.makeLiveActivityCoordinator()
        YishiWidgetIntegration.register(
            engine: launchState.engine, reminders: launchState.reminders, liveActivity: liveActivityCoordinator
        )
        #else
        YishiWidgetIntegration.register(engine: launchState.engine, reminders: launchState.reminders)
        #endif
        #if os(iOS)
        if AppleHealthMindfulBreakWriter.isSupported {
            launchState.engine.attachMindfulBreakRecorder(MindfulBreakRecorder(writer: AppleHealthMindfulBreakWriter()))
        }
        #endif
        #if os(macOS)
        macUITestDefaults = Self.makeMacUITestDefaults()
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        let demosMenu = MenuBarDemoState.from(arguments) != nil || arguments.contains { $0.hasPrefix("--demo-menu=") }
        if demosMenu || arguments.contains("--demo-settings"),
           let appearance = demoAppearance {
            NSApplication.shared.appearance = NSAppearance(named: appearance == .dark ? .darkAqua : .aqua)
        }
        #endif
        #endif
    }

    #if os(macOS)
    private static func makeMacUITestDefaults() -> UserDefaults? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("--mac-ui-test"),
              let bundleID = Bundle.main.bundleIdentifier else { return nil }
        let suite = "\(bundleID).ui-test"
        guard let defaults = UserDefaults(suiteName: suite) else { return nil }
        if args.contains("--mac-ui-test-reset") {
            defaults.removePersistentDomain(forName: suite)
            if args.contains("--mac-ui-test-sidebar-hidden") {
                defaults.set(MacSidebarState.hidden.rawValue, forKey: MacSidebarState.devicePreferenceKey)
            }
        }
        return defaults
        #else
        return nil
        #endif
    }

    private func placeMacUITestWindow() {
        #if DEBUG
        guard macUITestDefaults != nil,
              let window = NSApplication.shared.windows.first(where: {
                  $0.identifier?.rawValue == YishiMacWindowNavigation.windowID
              }),
              let screen = NSScreen.screens.first else { return }
        let width = ProcessInfo.processInfo.arguments
            .first { $0.hasPrefix("--mac-ui-test-window-width=") }
            .flatMap { Double($0.dropFirst("--mac-ui-test-window-width=".count)) } ?? 840
        let display = screen.visibleFrame
        let size = CGSize(width: width, height: 640)
        let origin = CGPoint(x: display.minX + 80, y: display.maxY - size.height - 50)
        let bounds = CGRect(origin: origin, size: size)
        window.setFrame(bounds, display: true)
        #endif
    }
    #endif

    struct LaunchState {
        let engine: PomodoroEngine
        let reminders: TaskReminderCoordinator?
        let calendarController: CalendarTimelineController
        let cloudSync: CloudFocusSync?
        var settingsSync: FocusSettingsSync?
        let initialTab: YishiTab
        let initialTimerPresented: Bool
        let demoInspectOffsetMinutes: Double?
        let demoOpenCalendarSheet: Bool
        let demoOpenQueueDetail: Bool
        let demoScrollToCandidates: Bool
        #if DEBUG
        var laterTestClock: ManualFocusClock?
        #endif
    }

    private static func makeLaunchState() -> LaunchState {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--seed-demo"), args.contains("--demo-schedule") {
            return makeScheduleDemoLaunchState(from: args)
        }
        if args.contains("--demo-later") || args.contains("--demo-today-order") || args.contains("--demo-resume-first") {
            if args.contains("--demo-later-reset"), !args.contains("--mac-ui-test") {
                UserDefaults.standard.removeObject(forKey: "planning.laterExpanded")
            }
            return makePlanningDemoLaunchState(from: args)
        }
        let mode = Bundle.main.object(forInfoDictionaryKey: "YishiSeedDemo") as? String
        let requestsDemo = args.contains("--seed-demo") || args.contains("--demo-settings")
        if requestsDemo || mode == "YES" || mode == "RECURRING" || mode == "MENU" {
            return makeDemoLaunchState(
                from: args,
                includeRecurringTask: mode == "RECURRING" || args.contains("--demo-recurring"),
                seedMenu: mode == "MENU"
            )
        }
        #endif

        let sync = CloudFocusSync.connect()
        let engine = sync?.focus ?? PomodoroEngine(store: CloudFocusSync.localStore())
        let settingsSync = FocusSettingsSync()
        settingsSync.attach(to: engine)
        YishiWidgetIntegration.publishChanges(from: engine)
        YishiStorageSupport.watch(engine, sync: sync)
        return LaunchState(
            engine: engine,
            reminders: TaskReminderCoordinator(engine: engine),
            calendarController: CalendarTimelineController(),
            cloudSync: sync,
            settingsSync: settingsSync,
            initialTab: .tasks,
            initialTimerPresented: false,
            demoInspectOffsetMinutes: nil,
            demoOpenCalendarSheet: false,
            demoOpenQueueDetail: false,
            demoScrollToCandidates: false
        )
    }

    #if DEBUG
    private static func makePlanningDemoLaunchState(from args: [String]) -> LaunchState {
        let calendar = Calendar.current
        let resumeFirst = args.contains("--demo-resume-first")
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: resumeFirst ? 9 : 12)) ?? Date()
        let clock = ManualFocusClock(initialDate: now)
        let seeded = FocusSeedData.makeInitialSnapshot(now: now).tasks
        let engine: PomodoroEngine
        if resumeFirst {
            engine = resumeFirstDemoEngine(seeded, clock: clock, args: args)
        } else {
            let tasks = args.contains("--demo-today-order")
                ? todayOrderDemoTasks(seeded, now: now, calendar: calendar)
                : laterDemoTasks(seeded, now: now, calendar: calendar, args: args)
            var snapshot = FocusStoreSnapshot(tasks: tasks, selectedTaskID: tasks.first?.id)
            FocusSeedData.seedCompletedHistory(in: &snapshot, now: now, calendar: calendar, arguments: args)
            let store = InMemoryFocusStore(initialSnapshot: snapshot)
            engine = PomodoroEngine(clock: clock, store: store)
        }
        return LaunchState(
            engine: engine,
            reminders: nil,
            calendarController: CalendarTimelineController(
                providers: [DebugCalendarProvider(anchorNow: now)], isDemoMode: true
            ),
            cloudSync: nil,
            initialTab: .tasks,
            initialTimerPresented: false,
            demoInspectOffsetMinutes: nil,
            demoOpenCalendarSheet: false,
            demoOpenQueueDetail: false,
            demoScrollToCandidates: false,
            laterTestClock: clock
        )
    }

    private static func makeDemoLaunchState(from args: [String], includeRecurringTask: Bool, seedMenu: Bool) -> LaunchState {
        let scrollToCandidates = args.contains("--demo-scroll-candidates")
        let (now, clock) = makeDemoClock(fixedTime: scrollToCandidates, args: args)
        let snapshot = makeDemoSnapshot(now: now, args: args, includeRecurringTask: includeRecurringTask, seedMenu: seedMenu)
        let demoStore = YishiStorageSupport.demoStore(snapshot) ?? TaskWidgetTestHost.store(seededWith: snapshot)
        #if os(macOS)
        let engine = makeMacDemoEngine(store: demoStore, clock: clock, now: now, args: args)
        #else
        let engine = PomodoroEngine(clock: clock, store: demoStore)
        #endif
        Self.applyDemoSettings(to: engine, args: args)
        let demosRunningOnce = seedRunningOnceTimer(in: engine, clock: clock, args: args)
        let demosStoppedEffort = args.contains("--demo-stopped-effort")
        if demosStoppedEffort, let clock = clock as? ManualFocusClock, let taskID = engine.selectedTaskID {
            engine.launchFocus(on: taskID)
            clock.advance(by: 25 * 60)
            engine.stopFocusSession()
            engine.launchFocus(on: taskID)
            clock.advance(by: 10 * 60)
        }
        var useReminders = !TaskWidgetTestHost.isEnabled && !demosRunningOnce
            && !args.contains("--demo-optional-queue-budget")
            && !args.contains(TimerAlertDeliveryProbe.seedArgument)
            && (!args.contains("--demo-settings") || args.contains("--demo-settings-notifications"))
        #if os(macOS)
        if MenuBarDemoState.from(args) != nil { useReminders = false }
        #endif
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
            || openSheet || inspectOffset != nil || demosStoppedEffort
        if showTimer, engine.activeSession == nil, let task = engine.selectedTask {
            engine.openTimer(for: .task(task.id))
            if args.contains(where: { $0.hasPrefix("--demo-preset=") }) {
                engine.selectDuration(minutes: snapshot.selectedPresetMinutes)
            }
        }
        return LaunchState(
            engine: engine,
            reminders: useReminders ? TaskReminderCoordinator(engine: engine) : nil,
            calendarController: calendarController,
            cloudSync: nil,
            initialTab: initialTab,
            initialTimerPresented: showTimer && (engine.timerDraft != nil || engine.activeSession != nil),
            demoInspectOffsetMinutes: inspectOffset,
            demoOpenCalendarSheet: openSheet,
            demoOpenQueueDetail: openQueueDetail,
            demoScrollToCandidates: scrollToCandidates
        )
    }

    #endif

    private var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Next"
    }

    private var demoAppearance: ColorScheme? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--seed-demo") || args.contains("--demo-settings") {
            if args.contains("--demo-dark") { return .dark }
            if args.contains("--demo-light") { return .light }
        }
        #endif
        return nil
    }

    private var mainView: some View {
        YishiRootView(
            engine: launchState.engine,
            calendarController: launchState.calendarController,
            initialTab: launchState.initialTab,
            initialTimerPresented: launchState.initialTimerPresented,
            initialDemoInspectOffsetMinutes: launchState.demoInspectOffsetMinutes,
            initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet,
            initialDemoOpenQueueDetail: launchState.demoOpenQueueDetail,
            initialDemoScrollToCandidates: launchState.demoScrollToCandidates
        )
        .environment(launchState.reminders)
        .environment(YishiStorageSupport.monitor(of: launchState.cloudSync))
        .dayReplayRoom()
        .preferredColorScheme(demoAppearance)
        #if DEBUG && os(iOS) && targetEnvironment(simulator)
        .transaction {
            if Self.disablesDemoAnimations { $0.disablesAnimations = true }
        }
        .transformEnvironment(\.openURL) {
            if Self.failsCalendarHandoff { $0 = OpenURLAction { _ in .discarded } }
        }
        #endif
        #if DEBUG
        .modifier(TaskWidgetTestHost(engine: launchState.engine))
        .environment(\.planningTestClock, planningTestClock)
        .environment(\.recordsScheduleOffsets, ProcessInfo.processInfo.arguments.contains("--demo-schedule-offsets"))
        .overlay(alignment: .bottomTrailing) { TimerAlertDeliveryProbe() }
        .transformEnvironment(\._accessibilityReduceMotion) {
            if ProcessInfo.processInfo.arguments.contains("--demo-reduce-motion") { $0 = true }
        }
        #if os(macOS)
        .environment(\.animatesTimerClose, ProcessInfo.processInfo.arguments.contains("--demo-animated-timer-close"))
        .macReminderTestOverlay(reminders: launchState.reminders, isHarnessRun: macUITestDefaults != nil)
        #endif
        #endif
    }

    #if DEBUG && os(iOS) && targetEnvironment(simulator)
    private static var disablesDemoAnimations: Bool {
        ProcessInfo.processInfo.arguments.contains("--demo-no-animations")
    }

    private static var failsCalendarHandoff: Bool {
        ProcessInfo.processInfo.arguments.contains("--demo-calendar-handoff-fails")
    }
    #endif

    #if DEBUG
    private var planningTestClock: ManualFocusClock? {
        ProcessInfo.processInfo.arguments.contains("--demo-later-clock-control") ? launchState.laterTestClock : nil
    }
    #endif

    var body: some Scene {
        #if os(macOS)
        Window(appName, id: YishiMacWindowNavigation.windowID) {
            mainView
                .defaultAppStorage(macUITestDefaults ?? .standard)
                .environment(\.restoresMacSidebarScene, macUITestDefaults == nil)
                .environment(macNavigation)
                .task { placeMacUITestWindow() }
                .task(id: scenePhase) {
                    if let sync = launchState.cloudSync { cloudNotifications.start(sync: sync) }
                    guard scenePhase == .active else { return }
                    await launchState.reminders?.appDidBecomeActive()
                    await launchState.cloudSync?.refresh()
                }
        }
        .windowToolbarStyle(.unified)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(macUITestDefaults == nil ? .automatic : .disabled)
        .commands {
            SidebarCommands()
            InspectorCommands()
            ScheduleCommands()
            YishiNavigationCommands(navigation: macNavigation)
            YishiSettingsCommands(navigation: macNavigation)
            #if DEBUG
            MenuBarFixtureCommands()
            #endif
        }
        .defaultSize(width: 840, height: 640)
        .windowResizability(.contentMinSize)

        YishiMenuBar(engine: launchState.engine, navigation: macNavigation, reminders: launchState.reminders)
        #else
        WindowGroup(appName) {
            mainView
                #if canImport(ActivityKit)
                .syncFocusLiveActivity(engine: launchState.engine, coordinator: liveActivityCoordinator)
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .background else { return }
                    Task { await timerCloseRefresh.schedule() }
                }
                #endif
                .task(id: scenePhase) {
                    guard scenePhase == .active else { return }
                    await launchState.reminders?.appDidBecomeActive()
                    await launchState.engine.refreshMindfulBreaks()
                    await launchState.cloudSync?.refresh()
                }
                .task(id: launchState.engine.mindfulBreakRecoveryDeadline) {
                    guard let deadline = launchState.engine.mindfulBreakRecoveryDeadline else { return }
                    try? await Task.sleep(for: .seconds(launchState.engine.delay(until: deadline)))
                    guard !Task.isCancelled else { return }
                    await launchState.engine.refreshMindfulBreaks()
                }
        }
        #if canImport(ActivityKit)
        .backgroundTask(.appRefresh(TimerCloseRefresh.identifier)) { [timerCloseRefresh] in
            await timerCloseRefresh.run()
        }
        #endif
        #endif
    }
}

#if os(macOS)
#if DEBUG
private extension View {
    @ViewBuilder
    func macReminderTestOverlay(reminders: TaskReminderCoordinator?, isHarnessRun: Bool) -> some View {
        let arguments = ProcessInfo.processInfo.arguments
        let exposesResponses = arguments.contains("--demo-reminder-delivery-probe")
        if isHarnessRun, let reminders, exposesResponses || arguments.contains("--demo-reminders") {
            overlay(alignment: .topLeading) {
                MacReminderDeliveryProbe(reminders: reminders, exposesResponses: exposesResponses)
            }
        } else {
            self
        }
    }
}

private struct MacReminderDeliveryProbe: View {
    let reminders: TaskReminderCoordinator
    let exposesResponses: Bool
    @State private var startedAt = Date()
    @State private var delivered: [UNNotificationRequest] = []
    @State private var categories: Set<UNNotificationCategory> = []

    var body: some View {
        VStack(alignment: .leading) {
            records
                .foregroundStyle(.clear)
                .allowsHitTesting(false)
            if exposesResponses, let first = delivered.first {
                HStack {
                    responseButton("Open", identifier: "open-delivered-reminder") {
                        reminders.respondToDeliveredTaskReminder(first)
                    }
                    ForEach(category?.actions ?? [], id: \.identifier) { action in
                        responseButton(action.title, identifier: "delivered-reminder-\(action.identifier)") {
                            reminders.respondToDeliveredTaskReminder(first, action: action.identifier)
                        }
                    }
                }
            }
        }
        .task {
            if exposesResponses { categories = await UNUserNotificationCenter.current().notificationCategories() }
            while !Task.isCancelled {
                let latest = await reminders.deliveredTaskReminders(since: startedAt)
                if latest.map(\.identifier) != delivered.map(\.identifier) { delivered = latest }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    @ViewBuilder private var records: some View {
        let titles = delivered.map(\.content.title)
        Text(verbatim: "Delivered task reminders\n" + titles.joined(separator: "\n"))
            .accessibilityIdentifier("mac-ui-delivered-reminders")
        if exposesResponses {
            Text(verbatim: "\(delivered.count)").accessibilityIdentifier("delivered-reminder-count")
            if let first = delivered.first {
                Text(verbatim: first.content.title).accessibilityIdentifier("delivered-reminder-title")
                Text(verbatim: first.content.body).accessibilityIdentifier("delivered-reminder-body")
            }
            if let category {
                Text(verbatim: category.identifier).accessibilityIdentifier("delivered-reminder-category")
            }
        }
    }

    private var category: UNNotificationCategory? {
        guard let identifier = delivered.first?.content.categoryIdentifier else { return nil }
        return categories.first { $0.identifier == identifier }
    }

    private func responseButton(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Color.clear
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityIdentifier(identifier)
    }
}
#endif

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
