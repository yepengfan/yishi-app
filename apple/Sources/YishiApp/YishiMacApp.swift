import Foundation
import SwiftUI
import YishiCore
import YishiUI

@main
struct YishiMacApp: App {
    @State private var launchState = Self.makeLaunchState()

    private struct LaunchState {
        let engine: PomodoroEngine
        let calendarController: CalendarTimelineController
        let demoInspectOffsetMinutes: Double?
        let demoOpenCalendarSheet: Bool
    }

    private static func makeLaunchState() -> LaunchState {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--seed-demo") {
            let now = Date()
            var snapshot = FocusSeedData.makeInitialSnapshot(now: now)
            if let presetArg = args.first(where: { $0.hasPrefix("--demo-preset=") }),
               let minutes = Int(presetArg.replacingOccurrences(of: "--demo-preset=", with: "")) {
                snapshot.selectedPresetMinutes = PomodoroEngine.clampedFocusDurationMinutes(minutes)
            }
            let demoStore = InMemoryFocusStore(initialSnapshot: snapshot)
            let engine = PomodoroEngine(store: demoStore)
            let calendarController = CalendarTimelineController(
                providers: [DebugCalendarProvider(anchorNow: now)],
                isDemoMode: true
            )
            let inspectOffset: Double? = args
                .first(where: { $0.hasPrefix("--demo-ribbon-offset-minutes=") })
                .flatMap {
                    Double($0.replacingOccurrences(of: "--demo-ribbon-offset-minutes=", with: ""))
                }
            let openSheet = args.contains("--demo-calendar-sheet")
            return LaunchState(
                engine: engine,
                calendarController: calendarController,
                demoInspectOffsetMinutes: inspectOffset,
                demoOpenCalendarSheet: openSheet
            )
        }
        #endif

        return LaunchState(
            engine: PomodoroEngine(),
            calendarController: CalendarTimelineController(),
            demoInspectOffsetMinutes: nil,
            demoOpenCalendarSheet: false
        )
    }

    var body: some Scene {
        #if os(macOS)
        WindowGroup("Yishi") {
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialDemoInspectOffsetMinutes: launchState.demoInspectOffsetMinutes,
                initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet
            )
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 840, height: 640)

        MenuBarExtra {
            YishiMenuBarControlsView(engine: launchState.engine)
        } label: {
            YishiMenuBarTimerLabel(engine: launchState.engine)
        }
        #else
        WindowGroup("Yishi") {
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialDemoInspectOffsetMinutes: launchState.demoInspectOffsetMinutes,
                initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet
            )
        }
        #endif
    }
}
