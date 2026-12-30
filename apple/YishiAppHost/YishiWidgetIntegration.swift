import AppIntents
import Foundation
import YishiCore
import YishiLiveActivity
import YishiUI
import YishiWidgets

struct YishiAppIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [TaskWidgetIntentsPackage.self] }
}

@MainActor
enum YishiWidgetIntegration {
    static func publishChanges(from engine: PomodoroEngine) {
        if let store = TaskWidgetStore() {
            engine.observeTaskWidgetChanges { [weak engine] in store.publish($0, at: engine?.currentDate ?? .now) }
        }
    }

    static func register(
        engine: PomodoroEngine, reminders: TaskReminderCoordinator?, liveActivity: (any FocusLiveActivityCoordinating)? = nil
    ) {
        // iOS can suspend the app as soon as a background action returns, so the action waits for both.
        let update: @MainActor () async -> Void = { [weak reminders] in
            liveActivity?.sync(engine.systemLiveActivitySnapshot())
            await reminders?.finishReconciliation()
            await liveActivity?.waitForUpdates()
        }
        reminders?.updateAfterCompletion(update)
        let actions = TaskWidgetActions(engine: engine, didRun: update)
        AppDependencyManager.shared.add(dependency: actions)
    }

    #if os(iOS) && canImport(ActivityKit)
    static func makeLiveActivityCoordinator() -> any FocusLiveActivityCoordinating {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--demo-no-live-activity") {
            return NoOpFocusLiveActivityCoordinator()
        }
        #endif
        return ActivityKitFocusCoordinator()
    }
    #endif
}
