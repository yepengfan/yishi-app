import SwiftUI
import YishiCore
import YishiLiveActivity
import YishiUI

@main
struct YishiAppEntry: App {
    @State private var engine = PomodoroEngine()
    #if os(iOS) && canImport(ActivityKit)
    private let liveActivityCoordinator = ActivityKitFocusCoordinator()
    #endif

    var body: some Scene {
        #if os(macOS)
        WindowGroup("Next - 一事") {
            YishiRootView(engine: engine)
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 460, height: 640)

        MenuBarExtra {
            YishiMenuBarControlsView(engine: engine)
        } label: {
            YishiMenuBarTimerLabel(engine: engine)
        }
        #else
        WindowGroup("Next - 一事") {
            #if os(iOS) && canImport(ActivityKit)
            YishiRootView(engine: engine)
                .syncFocusLiveActivity(engine: engine, coordinator: liveActivityCoordinator)
            #else
            YishiRootView(engine: engine)
            #endif
        }
        #endif
    }
}
