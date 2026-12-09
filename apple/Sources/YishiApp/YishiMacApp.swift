import Foundation
import SwiftUI
import YishiCore
import YishiUI

@main
struct YishiMacApp: App {
    @State private var engine = Self.makeEngine()

    private static func makeEngine() -> PomodoroEngine {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--seed-demo") {
            let demoStore = InMemoryFocusStore(
                initialSnapshot: FocusSeedData.makeInitialSnapshot(now: Date())
            )
            return PomodoroEngine(store: demoStore)
        }
        #endif
        return PomodoroEngine()
    }

    var body: some Scene {
        #if os(macOS)
        WindowGroup("Yishi") {
            YishiRootView(engine: engine)
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 840, height: 640)

        MenuBarExtra {
            YishiMenuBarControlsView(engine: engine)
        } label: {
            YishiMenuBarTimerLabel(engine: engine)
        }
        #else
        WindowGroup("Yishi") {
            YishiRootView(engine: engine)
        }
        #endif
    }
}
