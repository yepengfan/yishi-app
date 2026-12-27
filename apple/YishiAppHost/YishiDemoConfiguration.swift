#if DEBUG
#if os(macOS)
import AppKit
import ObjectiveC
import SwiftUI
#endif
import Foundation
import YishiCore
import YishiUI

#if os(macOS)
struct MenuBarFixtureCommands: Commands {
    var body: some Commands {
        if Bundle.main.object(forInfoDictionaryKey: "YishiSeedDemo") as? String == "MENU",
           ProcessInfo.processInfo.arguments.contains("--demo-menu-direct-open") {
            CommandMenu("Menu Bar Proof") {
                Button("Open Native Panel", action: openPanel)
            }
        }
    }

    private func openPanel() {
        let accessor = NSSelectorFromString("statusItem")
        guard let statusWindow = NSApp.windows.first(where: {
            $0.className.contains("NSStatusBarWindow") && $0.responds(to: accessor)
        }), let statusItem = statusWindow.value(forKey: "statusItem") as? NSStatusItem else {
            NSLog("Menu bar proof found no native status item window")
            return
        }
        captureStatusLabel(statusItem.button)

        let existingWindows = NSApp.windows.filter(\.isVisible)
        if #available(macOS 27, *) {
            // The seeded debug app can open its actual MenuBarExtra through AppKit's presentation session.
            let action = NSSelectorFromString("_beginExpandedInterfaceSession:")
            guard let method = class_getInstanceMethod(type(of: statusItem), action),
                  let encoding = method_getTypeEncoding(method), String(cString: encoding) == "v24@0:8d16" else {
                NSLog("Menu bar proof could not start the native status item presentation session")
                return
            }
            typealias BeginSession = @convention(c) (NSStatusItem, Selector, TimeInterval) -> Void
            let begin = unsafeBitCast(method_getImplementation(method), to: BeginSession.self)
            begin(statusItem, action, .greatestFiniteMagnitude)
        } else {
            statusItem.button?.performClick(nil)
        }
        Task { @MainActor in
            // The unattached fixture status item may place the native popup outside the display.
            for _ in 0..<40 {
                if let screen = NSScreen.screens.first,
                   let panel = NSApp.windows.first(where: { window in
                       window.isVisible && window.frame.width >= 300 && window.frame.height > NSStatusBar.system.thickness &&
                           !existingWindows.contains(window)
                   }) {
                    await keepPanelOnScreen(panel, screen: screen)
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
            NSLog("Menu bar proof found no visible native panel")
        }
    }

    private func keepPanelOnScreen(_ panel: NSWindow, screen: NSScreen) async {
        // A native resize can restore the offscreen status item anchor.
        while panel.isVisible && !Task.isCancelled {
            if !screen.frame.contains(panel.frame) {
                panel.setFrameTopLeftPoint(NSPoint(x: screen.frame.maxX - panel.frame.width - 120, y: screen.frame.maxY - 30))
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private func captureStatusLabel(_ button: NSStatusBarButton?) {
        let prefix = "--demo-menu-status-image="
        guard let argument = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix(prefix) }),
              let button, let icon = button.image else { return }
        let destination = URL(filePath: String(argument.dropFirst(prefix.count)))
        guard !FileManager.default.fileExists(atPath: destination.path) else { return }
        // A status item without a system host has a clipped window. Draw the live button's image and title offscreen.
        let title = NSMutableAttributedString(attributedString: button.attributedTitle)
        title.addAttribute(.foregroundColor, value: NSColor.labelColor, range: NSRange(location: 0, length: title.length))
        let titleSize = title.size()
        let spacing: CGFloat = title.length == 0 ? 0 : 4
        let size = NSSize(width: (icon.size.width + spacing + titleSize.width + 12).rounded(.up),
                          height: max(icon.size.height, titleSize.height) + 10)
        let tintedIcon = NSImage(size: icon.size, flipped: false) { frame in
            icon.draw(in: frame)
            NSColor.labelColor.setFill()
            frame.fill(using: .sourceAtop)
            return true
        }
        let rendered = NSImage(size: size, flipped: false) { frame in
            NSColor.windowBackgroundColor.setFill()
            frame.fill()
            let iconFrame = NSRect(origin: NSPoint(x: 6, y: (size.height - icon.size.height) / 2), size: icon.size)
            tintedIcon.draw(in: iconFrame)
            title.draw(at: NSPoint(x: iconFrame.maxX + spacing, y: (size.height - titleSize.height) / 2))
            return true
        }
        var data: Data?
        button.effectiveAppearance.performAsCurrentDrawingAppearance {
            data = rendered.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))?.representation(using: .png, properties: [:])
        }
        guard let data else { return }
        do {
            try button.title.write(to: destination.appendingPathExtension("txt"), atomically: true, encoding: .utf8)
            try data.write(to: destination, options: .atomic)
        } catch {
            NSLog("Menu bar proof could not save the native status label: %@", error.localizedDescription)
        }
    }
}
#endif

extension YishiAppEntry {
    static func resumeFirstDemoEngine(_ seeded: [TaskItem], clock: ManualFocusClock, args: [String]) -> PomodoroEngine {
        let now = clock.now()
        var primary = seeded[0]
        primary.deadline = args.contains("--demo-resume-no-today") ? nil : now.addingTimeInterval(14 * 3_600)
        primary.userOverrideMinutes = 10
        var resumed = seeded[1]
        resumed.deadline = nil
        resumed.importanceScore = 0.2
        resumed.userOverrideMinutes = 30
        var tasks = [primary, resumed]
        if args.contains("--demo-resume-urgent") || args.contains("--demo-resume-manual") {
            var other = seeded[2]
            other.deadline = now.addingTimeInterval(args.contains("--demo-resume-urgent") ? 1_800 : 13 * 3_600)
            other.importanceScore = 0.6
            other.userOverrideMinutes = 10
            tasks.append(other)
        }
        if args.contains("--demo-resume-break-over") {
            return urgentBreakOverEngine(Array(seeded.prefix(3)), clock: clock)
        }
        let store = InMemoryFocusStore(initialSnapshot: FocusStoreSnapshot(tasks: tasks, selectedTaskID: primary.id))
        let engine = PomodoroEngine(clock: clock, store: store)
        if args.contains("--demo-resume-manual") {
            engine.setTodayTaskOrder([tasks[2].id, primary.id])
        }
        if args.contains("--demo-resume-running") || args.contains("--demo-resume-stopped") {
            engine.startMenuBarTimer(for: resumed.id)
            clock.advance(by: 8 * 60)
            if args.contains("--demo-resume-stopped") {
                engine.stopFocusSession()
                engine.clearPlanningInspection()
            }
        }
        return engine
    }

    /// Three tasks at risk today. The last one has two finished focus blocks, and its second break is over.
    private static func urgentBreakOverEngine(_ seeded: [TaskItem], clock: ManualFocusClock) -> PomodoroEngine {
        var tasks = seeded
        for (index, minutes) in [240, 200, 160].enumerated() {
            tasks[index].deadline = clock.now().addingTimeInterval(9 * 3_600)
            tasks[index].importanceScore = 0.8
            tasks[index].userOverrideMinutes = minutes
        }
        let store = InMemoryFocusStore(initialSnapshot: FocusStoreSnapshot(tasks: tasks, selectedTaskID: tasks[0].id))
        let engine = PomodoroEngine(clock: clock, store: store)
        for _ in 1...2 {
            engine.startMenuBarTimer(for: tasks[2].id)
            for minutes in [25, 5] {
                clock.advance(by: TimeInterval(minutes * 60))
                engine.tick()
            }
        }
        return engine
    }

    static func todayOrderDemoTasks(_ seeded: [TaskItem], now: Date, calendar: Calendar) -> [TaskItem] {
        var overdue = seeded[0]
        overdue.deadline = calendar.date(byAdding: .day, value: -1, to: now)
        overdue.userOverrideMinutes = 60
        var today = seeded[1]
        today.deadline = now.addingTimeInterval(3 * 3_600)
        today.userOverrideMinutes = 30
        var tomorrow = seeded[3]
        tomorrow.deadline = calendar.date(byAdding: .day, value: 1, to: now)
        return [overdue, today, seeded[2], tomorrow]
    }

    static func laterDemoTasks(_ seeded: [TaskItem], now: Date, calendar: Calendar, args: [String]) -> [TaskItem] {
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
        return tasks
    }

    #if os(macOS)
    enum MenuBarDemoState: String {
        case idle, focusing, paused, rest = "break", breakOver = "break-over", overrun, empty, reordered

        static func from(_ arguments: [String]) -> Self? {
            let prefix = "--demo-menu-state="
            guard let argument = arguments.first(where: { $0.hasPrefix(prefix) }) else { return nil }
            return Self(rawValue: String(argument.dropFirst(prefix.count)))
        }

        var elapsedSeconds: TimeInterval? {
            switch self {
            case .idle, .empty, .reordered: nil
            case .focusing, .paused: 6 * 60
            case .rest: 25 * 60 + 48
            case .breakOver: 30 * 60
            case .overrun: 28 * 60 + 20
            }
        }
    }
    #endif

    #if os(macOS)
    static func makeMacDemoEngine(
        store: any FocusStoreProtocol, clock: any FocusClock, now: Date, args: [String]
    ) -> PomodoroEngine {
        if let menuState = MenuBarDemoState.from(args), let clock = clock as? ManualFocusClock {
            let settings = FocusSettings(endBehavior: menuState == .overrun ? .keepCounting : .automaticBreak)
            let engine = PomodoroEngine(clock: clock, store: store, settings: settings)
            if menuState == .reordered { FocusSeedData.moveReadingToTopOfToday(in: engine) }
            if let elapsed = menuState.elapsedSeconds, let id = engine.selectedTaskID {
                engine.startMenuBarTimer(for: id)
                clock.advance(by: elapsed)
                engine.tick()
                if menuState == .paused { engine.pauseFocus() }
            }
            return engine
        }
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

    static func makeDemoClock(fixedTime: Bool, args: [String]) -> (Date, any FocusClock) {
        let launchDate = Date()
        #if os(macOS)
        if MenuBarDemoState.from(args) != nil {
            let demoTime = Calendar.current.startOfDay(for: launchDate).addingTimeInterval(14 * 3_600 + 15 * 60)
            return (demoTime, ManualFocusClock(initialDate: demoTime))
        }
        #endif
        if args.contains("--demo-stopped-effort") || runningOncePhase(args) != nil {
            let morning = Calendar.current.startOfDay(for: launchDate).addingTimeInterval(10 * 3_600)
            return (morning, ManualFocusClock(initialDate: morning))
        }
        if let start = DemoLaunchTime.start(arguments: args, launchDate: launchDate) {
            return (start, AcceleratedFocusClock(start: start, rate: 1))
        }
        if fixedTime {
            let morning = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: launchDate) ?? launchDate
            // Queue suggestions require enough free time before the end of the day.
            return (morning, ManualFocusClock(initialDate: morning))
        }
        #if os(iOS)
        let clock = demoPhoneClock(start: launchDate, args: args)
        return (clock.now(), clock)
        #else
        let clock: any FocusClock = args.contains("--demo-settings")
            ? AcceleratedFocusClock(start: launchDate, rate: 8) : SystemFocusClock()
        return (launchDate, clock)
        #endif
    }

    static func makeDemoSnapshot(
        now: Date, args: [String], includeRecurringTask: Bool, seedMenu: Bool
    ) -> FocusStoreSnapshot {
        var snapshot = FocusSeedData.makeInitialSnapshot(now: now, includeRecurringTask: includeRecurringTask)
        if let titleArgument = args.first(where: { $0.hasPrefix("--demo-task-title=") }) {
            snapshot.tasks[0].title = String(titleArgument.dropFirst("--demo-task-title=".count))
        }
        if args.contains("--demo-optional-queue-budget") {
            DebugQueueSeedData.seedOptionalBudgetProof(in: &snapshot, now: now)
            snapshot.tasks = Array(snapshot.tasks.prefix(1))
        }
        if args.contains("--demo-task-first-today") { setTaskFirstDeadlines(in: &snapshot, now: now) }
        applyTaskFixtures(to: &snapshot, args: args)
        if args.contains("--demo-short-priority-list") { setShortPriorityList(in: &snapshot, now: now) }
        if args.contains("--demo-reminders") { setUpcomingReminders(in: &snapshot, now: now) }
        if args.contains("--demo-merged-reminders") {
            setMergedReminders(in: &snapshot, now: now, includeBrowsing: args.contains("--demo-reminder-browsing"))
        }
        if let presetArg = args.first(where: { $0.hasPrefix("--demo-preset=") }),
           let minutes = Int(presetArg.replacingOccurrences(of: "--demo-preset=", with: "")) {
            snapshot.selectedPresetMinutes = PomodoroEngine.clampedFocusDurationMinutes(minutes)
        }
        #if os(macOS)
        configureMenuSnapshot(&snapshot, now: now, args: args, seedMenu: seedMenu)
        #endif
        return snapshot
    }

    private static func applyTaskFixtures(to snapshot: inout FocusStoreSnapshot, args: [String]) {
        if args.contains("--demo-nested-steps") { FocusSeedData.seedNestedSteps(in: &snapshot) }
        if args.contains("--demo-stopped-effort") { setStoppedEffort(in: &snapshot) }
        if runningOncePhase(args) != nil { configureRunningOnceSnapshot(&snapshot, args: args) }
        if args.contains("--demo-recurring") {
            snapshot.tasks[0].reminder = .atTime
        }
    }

    #if os(macOS)
    private static func configureMenuSnapshot(
        _ snapshot: inout FocusStoreSnapshot, now: Date, args: [String], seedMenu: Bool
    ) {
        if let menuState = MenuBarDemoState.from(args) {
            FocusSeedData.setMenuBarPanelFixture(in: &snapshot, now: now, empty: menuState == .empty)
        } else if seedMenu || args.contains("--demo-menu=many") || args.contains("--demo-menu=none") {
            FocusSeedData.setMenuBarDeadlines(in: &snapshot, now: now, includeDueTasks: !args.contains("--demo-menu=none"))
        }
    }
    #endif

    static func applyDemoSettings(to engine: PomodoroEngine, args: [String]) {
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

    static func seedRunningOnceTimer(in engine: PomodoroEngine, clock: any FocusClock, args: [String]) -> Bool {
        guard let phase = runningOncePhase(args), let clock = clock as? ManualFocusClock else { return false }
        if phase == .overrun {
            engine.settings = FocusSettings(endBehavior: .keepCounting)
        }
        if args.contains("--demo-tab=queue") {
            engine.launchFocus(onQueueID: DebugQueueSeedData.readingQueueID)
        } else {
            guard let taskID = engine.selectedTaskID else { return false }
            engine.launchFocus(on: taskID)
            clock.advance(by: 25 * 60)
            engine.stopFocusSession()
            engine.launchFocus(on: taskID)
            clock.advance(by: 8 * 60)
            engine.stopFocusSession()
            engine.launchFocus(on: taskID)
        }
        switch phase {
        case .focusing: clock.advance(by: 10 * 60)
        case .paused:
            clock.advance(by: 10 * 60)
            engine.pauseFocus()
        case .breakTime: clock.advance(by: 26 * 60)
        case .overrun, .breakOver: clock.advance(by: 30 * 60)
        case .ready: return false
        }
        engine.tick()
        engine.clearPlanningInspection()
        return true
    }

    private static func configureRunningOnceSnapshot(_ snapshot: inout FocusStoreSnapshot, args: [String]) {
        if args.contains("--demo-tab=queue") {
            snapshot.queues = snapshot.queues.filter { $0.id == DebugQueueSeedData.readingQueueID }
        } else {
            setStoppedEffort(in: &snapshot, estimateMinutes: 100)
        }
    }

    private static func runningOncePhase(_ args: [String]) -> PomodoroPhase? {
        let prefix = "--demo-running-once="
        guard let argument = args.first(where: { $0.hasPrefix(prefix) }) else { return nil }
        switch argument.dropFirst(prefix.count) {
        case "focus": return .focusing
        case "paused": return .paused
        case "break": return .breakTime
        case "overrun": return .overrun
        case "break-over": return .breakOver
        default: return nil
        }
    }

    private static func setStoppedEffort(in snapshot: inout FocusStoreSnapshot, estimateMinutes: Int = 75) {
        snapshot.tasks[0].userOverrideMinutes = estimateMinutes
        snapshot.selectedTaskID = snapshot.tasks[0].id
        let taskID = snapshot.tasks[0].id
        snapshot.sessions.removeAll { $0.taskID == taskID }
    }

    private static func setUpcomingReminders(in snapshot: inout FocusStoreSnapshot, now: Date) {
        for (index, seconds) in [20, 80].enumerated() {
            snapshot.tasks[index].deadline = now.addingTimeInterval(TimeInterval(seconds))
            snapshot.tasks[index].reminder = .atTime
        }
    }

    private static func setMergedReminders(in snapshot: inout FocusStoreSnapshot, now: Date, includeBrowsing: Bool) {
        var tasks = FocusSeedData.makeReminderProofTasks(now: now)
        if includeBrowsing, let index = tasks.indices.last, let due = tasks[index].deadline {
            tasks[index].deadline = Calendar.current.date(byAdding: .day, value: 1, to: due)
            tasks[index].reminder = .oneDayBefore
            tasks.append(contentsOf: snapshot.tasks.filter { !$0.isCompleted && $0.deadline == nil })
        }
        snapshot.tasks = tasks
    }

    private static func setShortPriorityList(in snapshot: inout FocusStoreSnapshot, now: Date) {
        let calendar = Calendar.current
        let deadline = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: now) ?? now
        var task = snapshot.tasks[0]
        task.title = "Skill"
        task.deadline = deadline
        task.reminder = .atTime
        task.userOverrideMinutes = 101
        task.recurrenceSeriesID = task.id
        task.recurrence = TaskRecurrenceSchedule(rule: TaskRepeatRule(.daily), anchor: deadline, calendar: calendar)
        let later = snapshot.tasks[1...4].map { task in
            var task = task
            task.deadline = calendar.date(byAdding: .day, value: 1, to: deadline)
            return task
        }
        snapshot.tasks = [task] + later + snapshot.tasks.filter(\.isCompleted)
        snapshot.sessions.removeAll { $0.taskID == task.id }
        for block in 1...4 {
            let started = now.addingTimeInterval(-Double(block) * 3_600)
            snapshot.sessions.append(FocusSession(
                taskID: task.id, taskTitle: task.title, startedAt: started, endedAt: started.addingTimeInterval(1_500),
                plannedSeconds: 1_500, actualSeconds: 1_500, outcome: .completed
            ))
        }
    }

    #if os(iOS)
    static func demoPhoneClock(start: Date, args: [String]) -> any FocusClock {
        #if targetEnvironment(simulator)
        if args.contains("--demo-health") {
            // Keep synthetic Health timestamps safely in the past as the test clock accelerates.
            return AcceleratedFocusClock(start: start.addingTimeInterval(-3_600), rate: 8)
        }
        #endif
        let rate: Double = args.contains("--demo-live-activity") ? 2 : 8
        // An accelerated clock starts over at every launch, which would move a stored timer.
        return args.contains("--demo-settings") && TaskWidgetTestHost.storedDemoID == nil
            ? AcceleratedFocusClock(start: start, rate: rate) : SystemFocusClock()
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

    static func parseDemoTab(from args: [String]) -> YishiTab {
        guard let raw = args
            .first(where: { $0.hasPrefix("--demo-tab=") })?
            .replacingOccurrences(of: "--demo-tab=", with: "")
            .lowercased() else {
            return .tasks
        }
        switch raw {
        case "planning", "tasks": return .tasks
        case "queue": return .queue
        case "settings": return .settings
        default: return .tasks
        }
    }
}
#endif
