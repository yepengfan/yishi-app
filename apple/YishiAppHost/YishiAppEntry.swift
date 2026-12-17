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
    #endif

    init() {
        #if DEBUG && os(iOS) && targetEnvironment(simulator)
        if Self.disablesDemoAnimations { UIView.setAnimationsEnabled(false) }
        #endif
        launchState = Self.makeLaunchState()
        #if os(iOS) && canImport(ActivityKit)
        liveActivityCoordinator = YishiWidgetIntegration.makeLiveActivityCoordinator()
        YishiWidgetIntegration.register(engine: launchState.engine, liveActivity: liveActivityCoordinator)
        #else
        YishiWidgetIntegration.register(engine: launchState.engine)
        #endif
        #if os(iOS)
        if AppleHealthMindfulBreakWriter.isSupported {
            launchState.engine.attachMindfulBreakRecorder(MindfulBreakRecorder(writer: AppleHealthMindfulBreakWriter()))
        }
        #endif
        #if os(macOS)
        macUITestDefaults = Self.makeMacUITestDefaults()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--demo-menu=") || $0 == "--demo-settings" }),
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
        if args.contains("--demo-later") {
            if args.contains("--demo-later-reset"), !args.contains("--mac-ui-test") {
                UserDefaults.standard.removeObject(forKey: "planning.laterExpanded")
            }
            return makeLaterDemoLaunchState(from: args)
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
    private static func makeLaterDemoLaunchState(from args: [String]) -> LaunchState {
        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12)) ?? Date()
        let clock = ManualFocusClock(initialDate: now)
        let seeded = FocusSeedData.makeInitialSnapshot(now: now).tasks
        var repeating = seeded[0]
        repeating.deadline = now.addingTimeInterval(3_600)
        repeating.recurrence = repeating.deadline.map {
            TaskRecurrenceSchedule(rule: TaskRepeatRule(.daily), anchor: $0, calendar: calendar)
        }
        repeating.recurrenceSeriesID = UUID()
        if args.contains("--demo-radar-large-text") {
            repeating.deadline = now.addingTimeInterval(7 * 3_600)
            repeating.recurrence = nil
            repeating.recurrenceSeriesID = nil
            repeating.userOverrideMinutes = 10
            repeating.importanceScore = 0.5
        }
        var future = seeded[1]
        future.deadline = calendar.date(byAdding: .day, value: 3, to: now)
        future.importanceScore = TaskImportancePreset.normal.score
        let testsCalloutFallback = args.contains("--demo-radar-crowded")
        let testsCalloutPlacement = args.contains("--demo-radar-overlap") || testsCalloutFallback
        if testsCalloutPlacement {
            repeating.importanceScore = 0.60
            future.deadline = repeating.deadline
            #if os(macOS)
            future.importanceScore = 0.53
            #else
            future.importanceScore = 0.36
            #endif
        }
        var tasks = [repeating, future, seeded[2]] + seeded.filter(\.isCompleted).prefix(1)
        if testsCalloutPlacement {
            tasks.removeAll { $0.id == seeded[2].id }
        }
        if testsCalloutFallback {
            var above = seeded[2]
            above.deadline = repeating.deadline
            above.userOverrideMinutes = repeating.userOverrideMinutes
            above.importanceScore = 2 * repeating.importanceScore - future.importanceScore
            var beside = seeded[3]
            beside.deadline = nil
            beside.importanceScore = repeating.importanceScore
            tasks += [above, beside]
        }
        if args.contains("--demo-later-long-list") {
            tasks += seeded[3...8].map { task in
                var task = task
                task.deadline = calendar.date(byAdding: .day, value: 1, to: now)
                task.importanceScore = TaskImportancePreset.important.score
                return task
            }
        }
        let store = InMemoryFocusStore(initialSnapshot: FocusStoreSnapshot(tasks: tasks, selectedTaskID: repeating.id))
        return LaunchState(
            engine: PomodoroEngine(clock: clock, store: store),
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
        let demoStore = TaskWidgetTestHost.store(seededWith: snapshot)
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
        let useReminders = !TaskWidgetTestHost.isEnabled && !demosRunningOnce
            && (!args.contains("--demo-settings") || args.contains("--demo-settings-notifications"))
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

    #if os(macOS)
    private static func makeMacDemoEngine(
        store: any FocusStoreProtocol, clock: any FocusClock, now: Date, args: [String]
    ) -> PomodoroEngine {
        let overrunClock = args.contains("--demo-menu-overrun") ? ManualFocusClock(initialDate: now) : nil
        let effectiveClock = overrunClock.map { $0 as any FocusClock } ?? clock
        let settings = FocusSettings(endBehavior: overrunClock == nil ? .automaticBreak : .keepCounting)
        let engine = PomodoroEngine(clock: effectiveClock, store: store, settings: settings)
        if args.contains("--demo-menu-start") || overrunClock != nil, let id = engine.selectedTaskID {
            engine.startMenuBarTimer(for: id)
            if let overrunClock, let session = engine.activeSession {
                overrunClock.advance(by: session.plannedSeconds + 30)
                engine.tick()
            }
        }
        return engine
    }
    #endif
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
        .preferredColorScheme(demoAppearance)
        #if DEBUG && os(iOS) && targetEnvironment(simulator)
        .transaction {
            if Self.disablesDemoAnimations { $0.disablesAnimations = true }
        }
        #endif
        #if DEBUG
        .modifier(TaskWidgetTestHost(engine: launchState.engine))
        .environment(\.planningTestClock, planningTestClock)
        #if os(macOS)
        .macReminderTestOverlay(reminders: launchState.reminders, isHarnessRun: macUITestDefaults != nil)
        #endif
        #endif
    }

    #if DEBUG && os(iOS) && targetEnvironment(simulator)
    private static var disablesDemoAnimations: Bool {
        ProcessInfo.processInfo.arguments.contains("--demo-no-animations")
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
                    await launchState.reminders?.refreshAuthorization()
                    await launchState.cloudSync?.refresh()
                }
        }
        .windowToolbarStyle(.unified)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(macUITestDefaults == nil ? .automatic : .disabled)
        .commands {
            SidebarCommands()
            YishiSettingsCommands(navigation: macNavigation)
        }
        .defaultSize(width: 840, height: 640)
        .windowResizability(.contentMinSize)

        YishiMenuBar(engine: launchState.engine, navigation: macNavigation, reminders: launchState.reminders)
        #else
        WindowGroup(appName) {
            mainView
                #if canImport(ActivityKit)
                .syncFocusLiveActivity(engine: launchState.engine, coordinator: liveActivityCoordinator)
                #endif
                .task(id: scenePhase) {
                    guard scenePhase == .active else { return }
                    await launchState.engine.refreshMindfulBreaks()
                    await launchState.reminders?.refreshAuthorization()
                    await launchState.cloudSync?.refresh()
                }
                .task(id: launchState.engine.mindfulBreakRecoveryDeadline) {
                    guard let deadline = launchState.engine.mindfulBreakRecoveryDeadline else { return }
                    try? await Task.sleep(for: .seconds(launchState.engine.delay(until: deadline)))
                    guard !Task.isCancelled else { return }
                    await launchState.engine.refreshMindfulBreaks()
                }
        }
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
