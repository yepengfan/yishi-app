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

// LiveActivityIntent keeps iOS interactions in the app process even when the app is suspended.
#if os(iOS)
typealias TaskWidgetIntent = LiveActivityIntent
#else
typealias TaskWidgetIntent = AppIntent
#endif

struct StartWidgetTaskIntent: TaskWidgetIntent {
    static var title: LocalizedStringResource {
        LocalizedStringResource("Start focus", table: "WidgetIntents")
    }
    static let isDiscoverable = false
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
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

struct CompleteWidgetTaskIntent: TaskWidgetIntent {
    static var title: LocalizedStringResource {
        LocalizedStringResource("Complete task", table: "WidgetIntents")
    }
    static let isDiscoverable = false
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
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
