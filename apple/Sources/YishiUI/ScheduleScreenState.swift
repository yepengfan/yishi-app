import Foundation
import Observation
import SwiftUI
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

    /// Schedule links open the current day even when the page was left on another one.
    func showToday() {
        daySelection.returnToToday()
        highlightedTask = nil
        detail = nil
        #if os(iOS)
        // The breakdown is a sheet here and would cover the day. On Mac it is the inspector.
        showsBreakdown = false
        #endif
    }

    static func todayButtonAnimation(from wasToday: Bool, to isToday: Bool, reduceMotion: Bool) -> Animation? {
        wasToday != isToday && !reduceMotion ? .smooth(duration: 0.35) : nil
    }
}

/// A vertical timeline offset and the return to today it follows.
struct ScheduleTimelinePosition {
    let nowRequest: Int
    var offset: CGFloat
}
