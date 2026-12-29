#if os(iOS)
import BackgroundTasks
import OSLog
import SwiftUI
import YishiCore
import YishiLiveActivity

/// Asks iOS to wake the suspended app after Break over ends, so the Live Activity can go away.
/// ActivityKit has no end date for the future, and iOS chooses the exact moment of the wake-up.
@MainActor
struct TimerCloseRefresh {
    nonisolated static let identifier = "\(Bundle.main.bundleIdentifier ?? "com.yepengfan.yishi").close-timer"
    private static let logger = Logger(subsystem: "com.yepengfan.yishi", category: "live-activity")

    let engine: PomodoroEngine
    let liveActivity: any FocusLiveActivityCoordinating

    func schedule() async {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.identifier)
        guard let closing = engine.timerClosesAt else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.identifier)
        request.earliestBeginDate = closing
        do {
            try await BGTaskScheduler.shared.submitTaskRequest(request)
        } catch {
            Self.logger.notice("Timer wake-up not scheduled: \((error as NSError).code)")
        }
    }

    func run() async {
        engine.tick()
        liveActivity.sync(engine.systemLiveActivitySnapshot())
        await liveActivity.waitForUpdates()
        await schedule()
    }
}
#endif
