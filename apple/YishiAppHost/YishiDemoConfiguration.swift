#if DEBUG
import Foundation
import YishiCore
import YishiUI

extension YishiAppEntry {
    static func makeDemoClock(fixedTime: Bool, args: [String]) -> (Date, any FocusClock) {
        let launchDate = Date()
        if args.contains("--demo-stopped-effort") || runningOncePhase(args) != nil {
            let morning = Calendar.current.startOfDay(for: launchDate).addingTimeInterval(10 * 3_600)
            return (morning, ManualFocusClock(initialDate: morning))
        }
        let demoMorning = args.contains("--demo-morning")
        if fixedTime || demoMorning {
            let morning = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: launchDate) ?? launchDate
            if demoMorning { return (morning, AcceleratedFocusClock(start: morning, rate: 1)) }
            // Queue suggestions require enough free time before the end of the day.
            return (morning, ManualFocusClock(initialDate: morning))
        }
        #if os(iOS)
        return (launchDate, demoPhoneClock(start: launchDate, args: args))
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
        if args.contains("--demo-task-first-today") { setTaskFirstDeadlines(in: &snapshot, now: now) }
        if args.contains("--demo-stopped-effort") { setStoppedEffort(in: &snapshot) }
        if runningOncePhase(args) != nil { configureRunningOnceSnapshot(&snapshot, args: args) }
        if args.contains("--demo-recurring") {
            snapshot.tasks[0].reminder = .atTime
        }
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
        if seedMenu || args.contains("--demo-menu=many") || args.contains("--demo-menu=none") {
            FocusSeedData.setMenuBarDeadlines(in: &snapshot, now: now, includeDueTasks: !args.contains("--demo-menu=none"))
        }
        #endif
        return snapshot
    }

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
        case .ready, .overrun, .breakOver: return false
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
        default: return .tasks
        }
    }
}
#endif
