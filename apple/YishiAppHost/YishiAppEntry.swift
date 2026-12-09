import Foundation
import SwiftUI
import YishiCore
import YishiLiveActivity
import YishiUI

@main
struct YishiAppEntry: App {
    @State private var launchState = Self.makeLaunchState()
    #if os(iOS) && canImport(ActivityKit)
    private let liveActivityCoordinator = ActivityKitFocusCoordinator()
    #endif

    private struct LaunchState {
        let engine: PomodoroEngine
        let calendarController: CalendarTimelineController
        let demoExpandedOffsetMinutes: Double?
        let demoOpenCalendarSheet: Bool
    }

    private static func makeLaunchState() -> LaunchState {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--seed-demo") {
            let now = Date()
            var snapshot = FocusSeedData.makeInitialSnapshot(now: now)
            if let presetArg = args.first(where: { $0.hasPrefix("--demo-preset=") }),
               let minutes = Int(presetArg.replacingOccurrences(of: "--demo-preset=", with: "")),
               FocusPreset(rawValue: minutes) != nil {
                snapshot.selectedPresetMinutes = minutes
            }
            let demoStore = InMemoryFocusStore(initialSnapshot: snapshot)
            let engine = PomodoroEngine(store: demoStore)
            let calendarController = CalendarTimelineController(
                providers: [DebugCalendarProvider(anchorNow: now)],
                isDemoMode: true
            )
            let expandedOffset: Double? = args
                .first(where: { $0.hasPrefix("--demo-ribbon-expanded-offset-minutes=") })
                .flatMap {
                    Double($0.replacingOccurrences(of: "--demo-ribbon-expanded-offset-minutes=", with: ""))
                }
            let openSheet = args.contains("--demo-calendar-sheet")
            return LaunchState(
                engine: engine,
                calendarController: calendarController,
                demoExpandedOffsetMinutes: expandedOffset,
                demoOpenCalendarSheet: openSheet
            )
        }
        #endif

        return LaunchState(
            engine: PomodoroEngine(),
            calendarController: CalendarTimelineController(),
            demoExpandedOffsetMinutes: nil,
            demoOpenCalendarSheet: false
        )
    }

    var body: some Scene {
        #if os(macOS)
        WindowGroup("Next - 一事") {
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialDemoExpandedOffsetMinutes: launchState.demoExpandedOffsetMinutes,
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
        WindowGroup("Next - 一事") {
            #if os(iOS) && canImport(ActivityKit)
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialDemoExpandedOffsetMinutes: launchState.demoExpandedOffsetMinutes,
                initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet
            )
            .syncFocusLiveActivity(engine: launchState.engine, coordinator: liveActivityCoordinator)
            #else
            YishiRootView(
                engine: launchState.engine,
                calendarController: launchState.calendarController,
                initialDemoExpandedOffsetMinutes: launchState.demoExpandedOffsetMinutes,
                initialDemoOpenCalendarSheet: launchState.demoOpenCalendarSheet
            )
            #endif
        }
        #endif
    }
}
