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

    private static var storageID: UUID? {
        ProcessInfo.processInfo.environment["YISHI_WIDGET_TEST_ID"].flatMap(UUID.init(uuidString:))
    }

    static var isEnabled: Bool { storageID != nil }

    static func store(seededWith snapshot: FocusStoreSnapshot) -> any FocusStoreProtocol {
        guard let id = storageID else { return InMemoryFocusStore(initialSnapshot: snapshot) }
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
        if Self.isEnabled {
            VStack(spacing: 14) {
                TaskWidgetView(layout: .nextSmall, snapshot: engine.taskWidgetSnapshot(), date: engine.currentDate)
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
        } else {
            content
        }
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
            let count = try await renderMatrix(directory: directory)
            result = String(count)
        } catch {
            result = error.localizedDescription
        }
        #endif
    }
}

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
        let states = [("normal", normal), ("timing", renderEngine.taskWidgetSnapshot()), ("empty", .empty)]
        var count = 0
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
