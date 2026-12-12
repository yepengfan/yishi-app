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
        liveActivityCoordinator = Self.makeLiveActivityCoordinator()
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
                defaults.set(MacSidebarState.hiddenFull.rawValue, forKey: MacSidebarState.devicePreferenceKey)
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
              let screen = window.screen ?? NSScreen.main else { return }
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

    #if os(iOS) && canImport(ActivityKit)
    private static func makeLiveActivityCoordinator() -> any FocusLiveActivityCoordinating {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--demo-no-live-activity") {
            return NoOpFocusLiveActivityCoordinator()
        }
        #endif
        return ActivityKitFocusCoordinator()
    }
    #endif

    private struct LaunchState {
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
        let now = Date()
        let snapshot = makeDemoSnapshot(now: now, args: args, includeRecurringTask: includeRecurringTask, seedMenu: seedMenu)
        let demoStore = InMemoryFocusStore(initialSnapshot: snapshot)
        #if os(macOS)
        let engine = makeMacDemoEngine(store: demoStore, now: now, args: args)
        #else
        let clock = Self.demoPhoneClock(start: now, args: args)
        let engine = PomodoroEngine(clock: clock, store: demoStore)
        #endif
        Self.applyDemoSettings(to: engine, args: args)
        let useReminders = !args.contains("--demo-settings") || args.contains("--demo-settings-notifications")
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

    private static func makeDemoSnapshot(
        now: Date, args: [String], includeRecurringTask: Bool, seedMenu: Bool
    ) -> FocusStoreSnapshot {
        var snapshot = FocusSeedData.makeInitialSnapshot(now: now, includeRecurringTask: includeRecurringTask)
        if let titleArgument = args.first(where: { $0.hasPrefix("--demo-task-title=") }) {
            snapshot.tasks[0].title = String(titleArgument.dropFirst("--demo-task-title=".count))
        }
        if args.contains("--demo-task-first-today") { setTaskFirstDeadlines(in: &snapshot, now: now) }
        if args.contains("--demo-recurring") {
            snapshot.tasks[0].reminder = .atTime
        }
        if args.contains("--demo-reminders") {
            for (index, seconds) in [20, 50].enumerated() {
                snapshot.tasks[index].deadline = now.addingTimeInterval(TimeInterval(seconds))
                snapshot.tasks[index].reminder = .atTime
            }
        }
        if let presetArg = args.first(where: { $0.hasPrefix("--demo-preset=") }),
           let minutes = Int(presetArg.replacingOccurrences(of: "--demo-preset=", with: "")) {
            snapshot.selectedPresetMinutes = PomodoroEngine.clampedFocusDurationMinutes(minutes)
        }
        #if os(macOS)
        if seedMenu || args.contains("--demo-menu=many") || args.contains("--demo-menu=none") {
            FocusSeedData.setMenuBarDeadlines(in: &snapshot, now: now, includeDueTasks: !args.contains("--demo-menu=none"))
        }
        #endif
        return snapshot
    }

    private static func applyDemoSettings(to engine: PomodoroEngine, args: [String]) {
        #if os(iOS) && targetEnvironment(simulator)
        if args.contains("--demo-health") {
            engine.settings = FocusSettings(focusMinutes: 1, breakMinutes: 5)
        }
        #endif
        if args.contains("--demo-settings-short") {
            engine.settings = FocusSettings(
                focusMinutes: 2,
                breakMinutes: 2,
                endBehavior: args.contains("--demo-keep-counting") ? .keepCounting : .automaticBreak
            )
        }
    }

    #if os(iOS)
    private static func demoPhoneClock(start: Date, args: [String]) -> any FocusClock {
        #if targetEnvironment(simulator)
        if args.contains("--demo-health") {
            // Keep synthetic Health timestamps safely in the past as the test clock accelerates.
            return AcceleratedFocusClock(start: start.addingTimeInterval(-3_600), rate: 8)
        }
        #endif
        let rate: Double = args.contains("--demo-live-activity") ? 2 : 8
        return args.contains("--demo-settings") ? AcceleratedFocusClock(start: start, rate: rate) : SystemFocusClock()
    }
    #endif

    private static func setTaskFirstDeadlines(in snapshot: inout FocusStoreSnapshot, now: Date) {
        let calendar = Calendar.current
        guard let end = calendar.dateInterval(of: .day, for: now)?.end else { return }
        let firstDeadline = min(now.addingTimeInterval(3_600), end.addingTimeInterval(-120))
        snapshot.tasks[0].deadline = firstDeadline
        snapshot.tasks[1].deadline = end.addingTimeInterval(-1)
        if let rule = snapshot.tasks[0].recurrence?.rule {
            snapshot.tasks[0].recurrence = TaskRecurrenceSchedule(rule: rule, anchor: firstDeadline, calendar: calendar)
        }
    }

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

    #if os(macOS)
    private static func makeMacDemoEngine(store: InMemoryFocusStore, now: Date, args: [String]) -> PomodoroEngine {
        let overrunClock = args.contains("--demo-menu-overrun") ? ManualFocusClock(initialDate: now) : nil
        let accelerated = args.contains("--demo-settings") ? AcceleratedFocusClock(start: now, rate: 8) : nil
        let clock = overrunClock.map { $0 as any FocusClock } ?? accelerated.map { $0 as any FocusClock } ?? SystemFocusClock()
        let settings = FocusSettings(endBehavior: overrunClock == nil ? .automaticBreak : .keepCounting)
        let engine = PomodoroEngine(clock: clock, store: store, settings: settings)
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
        .environment(\.planningTestClock, planningTestClock)
        #if os(macOS)
        .overlay(alignment: .topLeading) {
            if macUITestDefaults != nil, ProcessInfo.processInfo.arguments.contains("--demo-reminders") {
                MacReminderDeliveryProbe()
            }
        }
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

        YishiMenuBar(engine: launchState.engine, navigation: macNavigation)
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
private struct MacReminderDeliveryProbe: View {
    @State private var startedAt = Date()
    @State private var titles: [String] = []

    var body: some View {
        Text(verbatim: "Delivered task reminders\n" + titles.joined(separator: "\n"))
            .foregroundStyle(.clear)
            .allowsHitTesting(false)
            .accessibilityIdentifier("mac-ui-delivered-reminders")
            .task {
                let center = UNUserNotificationCenter.current()
                while !Task.isCancelled {
                    let delivered = await center.deliveredNotifications().filter { notification in
                        notification.date >= startedAt
                            && notification.request.identifier.hasPrefix(TaskReminderRequest.identifierPrefix)
                    }.map { $0.request.content.title }
                    if titles != delivered { titles = delivered }
                    if titles.count >= 2 { return }
                    do {
                        try await Task.sleep(for: .milliseconds(250))
                    } catch {
                        return
                    }
                }
            }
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
