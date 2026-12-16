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

    func complete(_ id: UUID, displayedStepID: UUID?) async {
        engine.completeWidgetTask(id, displayedStepID: displayedStepID)
        await didRun()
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
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    #endif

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
    // Dynamic continuation allows OS 26 to route the background action to the app.
    // Neither action requests a foreground transition.
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    #endif

    @Parameter(title: LocalizedStringResource("Task", table: "WidgetIntents")) var taskID: String
    @Parameter(title: LocalizedStringResource("Step", table: "WidgetIntents")) var stepID: String?
    @Dependency private var actions: TaskWidgetActions

    init() {}

    init(taskID: UUID, stepID: UUID?) {
        self.taskID = taskID.uuidString
        self.stepID = stepID?.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let displayedStepID = stepID.flatMap(UUID.init(uuidString:))
        if let id = UUID(uuidString: taskID), stepID == nil || displayedStepID != nil {
            await actions.complete(id, displayedStepID: displayedStepID)
        }
        return .result()
    }
}
