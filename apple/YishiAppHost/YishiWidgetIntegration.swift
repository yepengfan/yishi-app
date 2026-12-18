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
            engine.observeTaskWidgetChanges(store.publish)
        }
    }

    static func register(
        engine: PomodoroEngine, reminders: TaskReminderCoordinator?, liveActivity: (any FocusLiveActivityCoordinating)? = nil
    ) {
        let actions = TaskWidgetActions(engine: engine) {
            liveActivity?.sync(engine.systemLiveActivitySnapshot())
            await reminders?.reconcileDeliveredTimerAlerts()
            await liveActivity?.waitForUpdates()
        }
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
