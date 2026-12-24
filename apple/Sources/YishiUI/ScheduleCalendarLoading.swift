import EventKit
import SwiftUI

/// Keeps the calendar events of the shown days loaded. It never asks for calendar access.
struct ScheduleCalendarLoading: ViewModifier {
    let state: ScheduleScreenState
    let range: DateInterval

    @Environment(\.scenePhase) private var scenePhase

    private struct Request: Equatable {
        let interval: DateInterval
        let changes: Int
        let scenePhase: ScenePhase
    }

    func body(content: Content) -> some View {
        content
            .task {
                guard !state.controller.isDemoMode else { return }
                for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
                    state.calendarChanges += 1
                }
            }
            .task(id: Request(interval: range, changes: state.calendarChanges, scenePhase: scenePhase)) {
                await state.load(range)
            }
    }
}
