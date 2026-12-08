import SwiftUI
import YishiCore
import YishiUI

@main
struct YishiAppEntry: App {
    @State private var engine = PomodoroEngine()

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
            YishiRootView(engine: engine)
        }
        #endif
    }
}
