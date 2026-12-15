import AppIntents
import Foundation
import YishiCore

public struct TaskWidgetIntentsPackage: AppIntentsPackage {}

@MainActor
public final class TaskWidgetActions {
    private let engine: PomodoroEngine
    private let didRun: @MainActor () async -> Void

    public init(engine: PomodoroEngine, didRun: @escaping @MainActor () async -> Void = {}) {
        self.engine = engine
        self.didRun = didRun
    }

    func start(_ id: UUID) async {
        engine.startWidgetTask(id)
        await didRun()
    }

    func complete(_ id: UUID) async {
        engine.completeWidgetTask(id)
        await didRun()
    }
}

// Starting an iOS Live Activity from a widget requires an intent that runs in the app process.
#if os(iOS)
typealias TaskWidgetStartIntent = LiveActivityIntent
#else
typealias TaskWidgetStartIntent = AppIntent
#endif

private enum WidgetIntentExecution {
    // Export both modes for OS 26, which uses dynamic continuation to route to the app.
    // The actions run in the background and never request foreground continuation.
    static let backgroundModes: IntentModes = [.background, .foreground(.dynamic)]
}

struct StartWidgetTaskIntent: TaskWidgetStartIntent {
    static var title: LocalizedStringResource {
        LocalizedStringResource("Start focus", table: "WidgetIntents")
    }
    static let isDiscoverable = false
    #if os(iOS)
    static let supportedModes: IntentModes = .background
    #else
    static let supportedModes = WidgetIntentExecution.backgroundModes
    #endif
    @available(iOS 27.0, macOS 27.0, *)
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
    static let supportedModes = WidgetIntentExecution.backgroundModes
    @available(iOS 27.0, macOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: LocalizedStringResource("Task", table: "WidgetIntents")) var taskID: String
    @Dependency private var actions: TaskWidgetActions

    init() {}

    init(taskID: UUID) {
        self.taskID = taskID.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: taskID) { await actions.complete(id) }
        return .result()
    }
}
