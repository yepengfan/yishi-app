#if DEBUG
#if os(iOS)
import ActivityKit
#else
import AppKit
#endif
import SwiftUI
import WidgetKit
import YishiCore
import YishiLiveActivity
import YishiWidgets

struct TaskWidgetTestHost: ViewModifier {
    let engine: PomodoroEngine
    @State private var result = "Pending"
    @State private var liveActivityPresent = false
    #if os(iOS)
    @State private var datePreviewIndex = 0
    #endif

    private static var storageID: UUID? {
        ProcessInfo.processInfo.environment["YISHI_WIDGET_TEST_ID"].flatMap(UUID.init(uuidString:))
    }

    static var isEnabled: Bool { storageID != nil }

    /// Keeps the demo data and a running timer across the launches of one iPhone test.
    static var storedDemoID: UUID? {
        #if os(iOS)
        ProcessInfo.processInfo.environment["YISHI_STORED_DEMO_ID"].flatMap(UUID.init(uuidString:))
        #else
        nil
        #endif
    }

    static func store(seededWith snapshot: FocusStoreSnapshot) -> any FocusStoreProtocol {
        guard let id = storageID ?? storedDemoID else { return InMemoryFocusStore(initialSnapshot: snapshot) }
        let url = URL.temporaryDirectory.appending(component: "yishi-widget-test-\(id.uuidString).json")
        let store = LocalFocusStore(fileURL: url)
        if (try? store.load()) == nil {
            var snapshot = snapshot
            if ProcessInfo.processInfo.environment["YISHI_WIDGET_TEST_CHECKLIST"] == "1" {
                snapshot = FocusStoreSnapshot(tasks: [
                    TaskItem(title: "Widget checklist", createdAt: .now, steps: [
                        TaskStep(title: "Review the draft", order: 0)
                    ])
                ])
            }
            try? store.save(snapshot)
        }
        return store
    }

    func body(content: Content) -> some View {
        if TodayWidgetTestHost.isEnabled {
            TodayWidgetTestHost(engine: engine)
        } else if Self.isEnabled {
            #if os(iOS)
            if ProcessInfo.processInfo.environment["YISHI_WIDGET_RENDER_DATES"] == "1" {
                datePreview
            } else {
                widgetTestBody
            }
            #else
            widgetTestBody
            #endif
        } else {
            content
        }
    }

    private var widgetTestBody: some View {
        VStack(spacing: 14) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                TaskWidgetView(layout: .nextSmall, snapshot: engine.taskWidgetSnapshot(), date: engine.currentDate)
            }
            .padding(15)
            .frame(width: 164, height: 164)
            .background(.background, in: .rect(cornerRadius: 22))
            Text(verbatim: engine.activeSession?.taskTitle ?? "Ready")
                .accessibilityIdentifier("widget-timed-task")
            Text(verbatim: engine.activeSession.map { String(Int($0.plannedSeconds)) } ?? "")
                .accessibilityIdentifier("widget-timed-seconds")
            Text(verbatim: engine.completedTasksSortedByRecency.map(\.title).joined(separator: "\n"))
                .accessibilityIdentifier("widget-completed-tasks")
            Text(verbatim: engine.sessions.filter { $0.queueID == nil }.map(\.taskTitle).joined(separator: "\n"))
                .accessibilityIdentifier("widget-focus-history")
            #if os(iOS)
            if liveActivityPresent {
                Image(systemName: "checkmark")
                    .accessibilityLabel("Live Activity")
                    .accessibilityIdentifier("widget-live-activity")
            }
            #else
            Text(verbatim: result)
                .accessibilityIdentifier("widget-render-result")
            #endif
        }
        .task(id: engine.activeSession?.sessionID) { await updateLiveActivityStatus() }
        .task { await renderMatrixIfRequested() }
    }

    private func updateLiveActivityStatus() async {
        #if os(iOS)
        guard let session = engine.activeSession else {
            liveActivityPresent = false
            return
        }
        let until = ContinuousClock.now + .seconds(8)
        while !Task.isCancelled && ContinuousClock.now < until {
            if Activity<FocusActivityAttributes>.activities.contains(where: { $0.attributes.sessionID == session.sessionID }) {
                liveActivityPresent = true
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        #endif
    }

    private func renderMatrixIfRequested() async {
        #if os(macOS)
        guard let path = ProcessInfo.processInfo.environment["YISHI_WIDGET_RENDER_DIRECTORY"] else { return }
        do {
            let directory = URL(filePath: path, directoryHint: .isDirectory)
            let count = if ProcessInfo.processInfo.environment["YISHI_WIDGET_RENDER_DATES"] == "1" {
                try await renderDateMatrix(directory: directory)
            } else {
                try await renderMatrix(directory: directory)
            }
            result = String(count)
        } catch {
            result = error.localizedDescription
        }
        #endif
    }
}

private extension TaskWidgetTestHost {
    enum DateFixture: String, CaseIterable {
        case main, later, mixed, overdue, overdueToday, repeating, manualToday, resumeToday, resumeUndated
    }

    static func dateSnapshot(_ fixture: DateFixture, date: Date, calendar: Calendar) throws -> TaskWidgetSnapshot {
        switch fixture {
        case .resumeToday, .resumeUndated:
            return try resumeSnapshot(date: date, calendar: calendar, hasToday: fixture == .resumeToday)
        default:
            return try standardDateSnapshot(fixture, date: date, calendar: calendar)
        }
    }

    static func standardDateSnapshot(_ fixture: DateFixture, date: Date, calendar: Calendar) throws -> TaskWidgetSnapshot {
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: date), store: store)
        let heroIsOverdue = fixture == .overdue || fixture == .overdueToday
        let heroDeadline = date.addingTimeInterval(heroIsOverdue ? -172_800 : 3_600)
        let title = fixture == .manualToday ? "Budget report" : "First task"
        let first = engine.addTask(title: title, importanceScore: 0.95, deadline: heroDeadline, calendar: calendar)
        let future = date.addingTimeInterval(86_400)
        switch fixture {
        case .main:
            engine.addTask(title: "Undated report", calendar: calendar)
            engine.addTask(title: "Evening", deadline: date.addingTimeInterval(28_800), calendar: calendar)
        case .later:
            engine.addTask(title: "Future report", deadline: future, calendar: calendar)
            engine.addTask(title: "Future review", deadline: future.addingTimeInterval(86_400), calendar: calendar)
        case .mixed:
            engine.addTask(title: "Undated report", calendar: calendar)
            engine.addTask(title: "Future report", deadline: future, calendar: calendar)
        case .overdue:
            engine.addTask(
                title: "Late report", importanceScore: 0.2, deadline: date.addingTimeInterval(-86_400), calendar: calendar
            )
        case .overdueToday:
            engine.addTask(
                title: "Read mail", importanceScore: 0.2, deadline: date.addingTimeInterval(-3_600), calendar: calendar
            )
        case .repeating:
            try seedCompletedWidgetOccurrence(in: engine, date: date, calendar: calendar)
        case .manualToday:
            guard let first, let moved = engine.addTask(
                title: "Moved first", deadline: date.addingTimeInterval(10_800), calendar: calendar
            ), engine.setTodayTaskOrder([moved.id, first.id], calendar: calendar) else {
                throw CocoaError(.fileWriteUnknown)
            }
            engine.addTask(title: "New today task", deadline: date.addingTimeInterval(21_600), calendar: calendar)
        case .resumeToday, .resumeUndated:
            throw CocoaError(.fileWriteUnknown)
        }
        return engine.taskWidgetSnapshot()
    }

    static func seedCompletedWidgetOccurrence(in engine: PomodoroEngine, date: Date, calendar: Calendar) throws {
        let today = TaskItem.encodedAllDayDeadline(for: date, calendar: calendar)
        let tomorrow = date.addingTimeInterval(86_400)
        guard let original = engine.addTask(
            title: "Daily reading", deadline: today, isDueAllDay: true,
            repeatRule: TaskRepeatRule(.daily), calendar: calendar
        ) else { throw CocoaError(.fileWriteUnknown) }
        engine.completeTask(original.id)
        guard engine.incompleteTasks.contains(where: { task in
            task.recurrencePredecessorID == original.id
                && task.displayDeadline(calendar: calendar).map { calendar.isDate($0, inSameDayAs: tomorrow) } == true
        }) else { throw CocoaError(.fileWriteUnknown) }
    }

    static func resumeSnapshot(date: Date, calendar: Calendar, hasToday: Bool) throws -> TaskWidgetSnapshot {
        let clock = ManualFocusClock(initialDate: date.addingTimeInterval(-60))
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        engine.addTask(
            title: "Budget report", importanceScore: 0.95, deadline: hasToday ? date.addingTimeInterval(13 * 3_600) : nil,
            userOverrideMinutes: 10, calendar: calendar
        )
        guard let resumed = engine.addTask(title: "Resume note", importanceScore: 0.2, calendar: calendar) else {
            throw CocoaError(.fileWriteUnknown)
        }
        engine.startMenuBarTimer(for: resumed.id)
        clock.set(date)
        engine.stopFocusSession()
        return engine.taskWidgetSnapshot()
    }

    static func dateFixtureReference(in calendar: Calendar) throws -> Date {
        guard let date = calendar.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 10)) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return date
    }
}

#if os(iOS)
private extension TaskWidgetTestHost {
    var datePreview: some View {
        let fixtures = DateFixture.allCases
        let isAccessory = datePreviewIndex >= fixtures.count * 4
        let fixture = isAccessory ? .manualToday : fixtures[datePreviewIndex / 4]
        let dark = datePreviewIndex % 4 >= 2
        let layouts: [TaskWidgetLayout] = isAccessory ? [.inline, .rectangular] : [.nextMedium, .nextLarge]
        let layout = layouts[datePreviewIndex % 2]
        let calendar = Calendar.current
        let locale = ProcessInfo.processInfo.environment["YISHI_WIDGET_RENDER_LANGUAGE"].map(Locale.init(identifier:)) ?? .current
        let identifier = "\(fixture.rawValue)-\(dark ? "dark" : "light")-\(layout.rawValue)"

        return VStack {
            if let date = try? Self.dateFixtureReference(in: calendar),
               let snapshot = try? Self.dateSnapshot(fixture, date: date, calendar: calendar) {
                TaskWidgetView(layout: layout, snapshot: snapshot, date: date)
                    .padding(16)
                    .frame(width: 338, height: layout == .nextLarge ? 354 : 158)
                    .background(.background, in: .rect(cornerRadius: 22))
                    .environment(\.locale, locale)
                    .environment(\.colorScheme, dark ? .dark : .light)
                    .environment(\.widgetRenderingMode, .fullColor)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(identifier)
                    .accessibilityIdentifier("widget-date-preview")
            }
            Button("Next image") { datePreviewIndex = (datePreviewIndex + 1) % ((fixtures.count + 1) * 4) }
                .accessibilityIdentifier("widget-date-next-image")
        }
    }
}
#endif

#if os(macOS)
private extension TaskWidgetTestHost {
    enum Appearance: String, CaseIterable {
        case light, dark, tinted

        var scheme: ColorScheme { self == .light ? .light : .dark }
        var mode: WidgetRenderingMode { self == .tinted ? .accented : .fullColor }
    }

    func renderMatrix(directory: URL) async throws -> Int {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let locale = ProcessInfo.processInfo.environment["YISHI_WIDGET_RENDER_LANGUAGE"].map(Locale.init(identifier:)) ?? .current
        let calendar = Calendar.current
        let now = engine.currentDate
        let date = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: now) ?? now
        let clock = ManualFocusClock(initialDate: date.addingTimeInterval(-600))
        let renderEngine = PomodoroEngine(
            clock: clock,
            store: InMemoryFocusStore(initialSnapshot: FocusSeedData.makeInitialSnapshot(now: date))
        )
        if let task = renderEngine.taskWidgetSnapshot().nextTasks(at: date, calendar: calendar).first {
            if let source = renderEngine.tasks.first(where: { $0.id == task.id }) {
                renderEngine.updateTask(
                    source.id, title: source.title, importanceScore: source.importanceScore,
                    deadline: source.deadline, userOverrideMinutes: source.userOverrideMinutes,
                    isDueAllDay: source.isDueAllDay, steps: renderChecklist
                )
            }
            renderEngine.startWidgetTask(task.id)
            clock.set(date)
            renderEngine.stopFocusSession()
        }
        let normal = renderEngine.taskWidgetSnapshot()
        if let task = normal.nextTasks(at: date, calendar: calendar).first {
            renderEngine.startWidgetTask(task.id)
        }
        let timing = renderEngine.taskWidgetSnapshot()
        var count = try await renderSparseNextUp(from: renderEngine, at: date, locale: locale, to: directory)
        if let task = normal.nextTasks(at: date, calendar: calendar).first {
            if let step = task.checklist?.next { renderEngine.completeWidgetTask(task.id, displayedStepID: step.id) }
            renderEngine.completeWidgetTask(task.id)
        }
        let states = [
            ("normal", normal), ("timing", timing), ("done", renderEngine.taskWidgetSnapshot()), ("empty", .empty)
        ]
        for (state, snapshot) in states {
            for appearance in Appearance.allCases {
                for layout in TaskWidgetLayout.allCases {
                    try Task.checkCancellation()
                    let file = directory.appending(component: "\(state)-\(appearance.rawValue)-\(layout.rawValue).png")
                    let view = TaskWidgetView(layout: layout, snapshot: snapshot, date: date)
                    try render(view, layout: layout, locale: locale, appearance: appearance, to: file)
                    count += 1
                    await Task.yield()
                }
            }
        }
        return count
    }

    func renderSparseNextUp(
        from engine: PomodoroEngine, at date: Date, locale: Locale, to directory: URL
    ) async throws -> Int {
        let ranked = engine.taskWidgetSnapshot().nextTasks(at: date, calendar: .current)
        var count = 0
        for laterCount in 1...2 {
            let ids = Set(ranked.prefix(laterCount + 1).map(\.id))
            let store = InMemoryFocusStore(initialSnapshot: FocusStoreSnapshot(
                tasks: engine.tasks.filter { $0.isCompleted || ids.contains($0.id) }, sessions: engine.sessions
            ))
            let fixture = PomodoroEngine(clock: ManualFocusClock(initialDate: date), store: store)
            if let first = ranked.first {
                fixture.startWidgetTask(first.id)
            }
            let snapshot = fixture.taskWidgetSnapshot()
            for appearance in [Appearance.light, .dark] {
                for layout in [TaskWidgetLayout.nextMedium, .nextLarge] {
                    try Task.checkCancellation()
                    let filename = "later-\(laterCount)-\(appearance.rawValue)-\(layout.rawValue).png"
                    let view = TaskWidgetView(layout: layout, snapshot: snapshot, date: date)
                    try render(view, layout: layout, locale: locale, appearance: appearance,
                               to: directory.appending(component: filename))
                    count += 1
                    await Task.yield()
                }
            }
        }
        return count
    }

    func renderDateMatrix(directory: URL) async throws -> Int {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let locale = ProcessInfo.processInfo.environment["YISHI_WIDGET_RENDER_LANGUAGE"].map(Locale.init(identifier:)) ?? .current
        let calendar = Calendar.current
        let date = try Self.dateFixtureReference(in: calendar)
        var count = 0
        for fixture in DateFixture.allCases {
            let snapshot = try Self.dateSnapshot(fixture, date: date, calendar: calendar)
            for appearance in [Appearance.light, .dark] {
                for layout in [TaskWidgetLayout.nextMedium, .nextLarge] {
                    try Task.checkCancellation()
                    let filename = "\(fixture.rawValue)-\(appearance.rawValue)-\(layout.rawValue).png"
                    let view = TaskWidgetView(layout: layout, snapshot: snapshot, date: date)
                    try render(view, layout: layout, locale: locale, appearance: appearance,
                               to: directory.appending(component: filename))
                    count += 1
                    await Task.yield()
                }
            }
        }
        return count
    }

    var renderChecklist: [TaskStep] {
        [
            TaskStep(title: String(localized: "List access patterns", table: "WidgetIntents"), isDone: true, order: 0),
            TaskStep(title: String(localized: "Review the draft", table: "WidgetIntents"), order: 1)
        ]
    }

    func render(
        _ view: TaskWidgetView, layout: TaskWidgetLayout, locale: Locale, appearance: Appearance, to file: URL
    ) throws {
        let dimensions = size(for: layout)
        let renderer = ImageRenderer(content:
            view
                .padding(isAccessory(layout) ? 2 : 16)
                .frame(width: dimensions.width, height: dimensions.height, alignment: .center)
                .background(.background, in: .rect(cornerRadius: isAccessory(layout) ? 0 : 22))
                .environment(\.locale, locale)
                .environment(\.colorScheme, appearance.scheme)
                .environment(\.widgetRenderingMode, appearance.mode)
        )
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: file)
    }

    func isAccessory(_ layout: TaskWidgetLayout) -> Bool {
        switch layout {
        case .inline, .rectangular, .circular: true
        default: false
        }
    }

    func size(for layout: TaskWidgetLayout) -> CGSize {
        switch layout {
        case .nextSmall: CGSize(width: 158, height: 158)
        case .nextMedium, .quadrantsMedium: CGSize(width: 338, height: 158)
        case .nextLarge, .quadrantsLarge: CGSize(width: 338, height: 354)
        case .inline: CGSize(width: 245, height: 22)
        case .rectangular: CGSize(width: 158, height: 72)
        case .circular: CGSize(width: 72, height: 72)
        }
    }
}
#endif
#endif
