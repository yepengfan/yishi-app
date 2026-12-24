import Foundation
import Observation
import YishiCore

@MainActor
@Observable
final class ScheduleScreenState {
    struct LoadedDays {
        let interval: DateInterval
        let authorization: CalendarAuthorizationState
        let events: [CalendarEvent]

        func includes(_ day: DateInterval) -> Bool {
            interval.start <= day.start && interval.end >= day.end
        }
    }

    let controller: CalendarTimelineController
    var daySelection = ScheduleDaySelection()
    var highlightedTask: UUID?
    var loadedDays: LoadedDays?
    var detail: ScheduleDetail?
    /// Where the timeline was left, so returning to the page shows the same hours.
    /// Nothing displays it, and tracking it would rebuild the page on every scroll frame.
    @ObservationIgnored var timelinePosition: ScheduleTimelinePosition?
    #if os(macOS)
    var showsBreakdown = true
    #else
    var showsBreakdown = false
    #endif

    init(calendarController: CalendarTimelineController?) {
        controller = calendarController ?? CalendarTimelineController()
    }

    /// Choosing Schedule again, its shortcut and Schedule links open today around now, even when the page was left
    /// on another day.
    func showToday() {
        daySelection.returnToToday()
        highlightedTask = nil
        detail = nil
        #if os(iOS)
        // The breakdown is a sheet here and would cover the day. On Mac it is the inspector.
        showsBreakdown = false
        #endif
    }

    /// The Schedule tab or sidebar row chosen while Schedule is showing returns to today around now.
    /// Opening Schedule from another page keeps the day and hours where they were left.
    func chooseSchedule(whileShowing: Bool) {
        guard whileShowing else { return }
        showToday()
    }
}

/// A vertical timeline offset and the return to today it follows.
struct ScheduleTimelinePosition {
    let nowRequest: Int
    var offset: CGFloat
}
