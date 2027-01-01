import AppIntents
import Foundation
import os
import YishiCore

public struct TaskWidgetIntentsPackage: AppIntentsPackage {}

@MainActor
public final class TaskWidgetActions {
    private static let logger = Logger(subsystem: "com.yepengfan.yishi", category: "Storage")
    private let engine: PomodoroEngine
    private let didRun: @MainActor () async -> Void

    public init(engine: PomodoroEngine, didRun: @escaping @MainActor () async -> Void = {}) {
        self.engine = engine
        self.didRun = didRun
    }

    func start(_ id: UUID) async {
        guard isStorageOpen() else { return }
        engine.startWidgetTask(id)
        await didRun()
    }

    func complete(_ id: UUID, displayedStepID: UUID?) async {
        guard isStorageOpen() else { return }
        engine.completeWidgetTask(id, displayedStepID: displayedStepID)
        await didRun()
    }

    func undoCompletion(_ id: UUID) async {
        guard isStorageOpen() else { return }
        engine.undoWidgetCompletion(id)
        await didRun()
    }

    /// The tap was meant for the row that stood in this place a moment before.
    func ignoresTap(onRowMovedAt movedAt: Date?) -> Bool { engine.ignoresWidgetTap(onRowMovedAt: movedAt) }

    /// The app has to ask how much of a forgotten timer to record.
    func asksInApp(_ id: UUID, displayedStepID: UUID?) -> Bool {
        isStorageOpen() && engine.asksBeforeCompletingWidgetTask(id, displayedStepID: displayedStepID)
    }

    func askInApp(_ id: UUID) { engine.requestCompletion(of: id) }

    /// While the device is locked the data file can be closed. The action then has no effect.
    private func isStorageOpen() -> Bool {
        guard !engine.openStorage() else { return true }
        Self.logger.notice("A widget action had no effect because the data file cannot be opened yet")
        return false
    }
}

// Starting an iOS Live Activity from a widget requires an intent that runs in the app process.
#if os(iOS)
typealias TaskWidgetStartIntent = LiveActivityIntent
#else
typealias TaskWidgetStartIntent = AppIntent
#endif

struct StartWidgetTaskIntent: TaskWidgetStartIntent {
    static var title: LocalizedStringResource {
        LocalizedStringResource("Start focus", table: "WidgetIntents")
    }
    static let isDiscoverable = false
    #if os(iOS)
    static let supportedModes: IntentModes = .background
    #else
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    #endif
    @available(macOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: LocalizedStringResource("Task", table: "WidgetIntents")) var taskID: String
    @Dependency private var actions: TaskWidgetActions

    init() {}

    init(taskID: UUID) {
        self.taskID = taskID.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: taskID) { await actions.start(id) }
        return .result()
    }
}

struct CompleteWidgetTaskIntent: AppIntent {
    static var title: LocalizedStringResource {
        LocalizedStringResource("Complete task", table: "WidgetIntents")
    }
    static let isDiscoverable = false
    // Dynamic continuation allows macOS 26 to route the background action to the app.
    // Only a forgotten timer brings the app forward, because the app asks how much time to record.
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @available(macOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: LocalizedStringResource("Task", table: "WidgetIntents")) var taskID: String
    @Parameter(title: LocalizedStringResource("Step", table: "WidgetIntents")) var stepID: String?
    @Parameter(title: LocalizedStringResource("Undo completion", table: "WidgetIntents"), default: false) var takesBack: Bool
    @Parameter(title: LocalizedStringResource("Row moved at", table: "WidgetIntents")) var movedAt: Date?
    @Dependency private var actions: TaskWidgetActions

    init() {}

    /// - Parameter movedAt: The time the row came to its place, if that was a moment ago.
    init(task: TaskWidgetItem, movedAt: Date?) {
        taskID = task.id.uuidString
        stepID = task.isDone ? nil : task.checklist?.next?.id.uuidString
        takesBack = task.isDone
        self.movedAt = movedAt
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let displayedStepID = stepID.flatMap(UUID.init(uuidString:))
        if let id = UUID(uuidString: taskID), stepID == nil || displayedStepID != nil,
           !actions.ignoresTap(onRowMovedAt: movedAt) {
            if takesBack {
                await actions.undoCompletion(id)
            } else if actions.asksInApp(id, displayedStepID: displayedStepID) {
                try await continueInForeground(alwaysConfirm: false)
                actions.askInApp(id)
            } else {
                await actions.complete(id, displayedStepID: displayedStepID)
            }
        }
        return .result()
    }
}
