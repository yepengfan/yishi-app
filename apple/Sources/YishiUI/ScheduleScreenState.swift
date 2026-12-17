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
    #if os(macOS)
    var showsBreakdown = true
    #else
    var showsBreakdown = false
    #endif

    init(calendarController: CalendarTimelineController?) {
        controller = calendarController ?? CalendarTimelineController()
    }
}
