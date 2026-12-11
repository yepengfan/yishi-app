import Foundation

public extension PomodoroEngine {
    /// Returns whether a calendar ID is currently excluded from timeline conflict checks.
    func isCalendarHidden(_ calendarID: String) -> Bool {
        hiddenCalendarIDs.contains(calendarID)
    }

    /// Sets whether a calendar ID is hidden from timeline rendering and conflict evaluation.
    func setCalendarHidden(_ calendarID: String, hidden: Bool) {
        let changed: Bool
        if hidden {
            changed = hiddenCalendarIDs.insert(calendarID).inserted
        } else {
            changed = hiddenCalendarIDs.remove(calendarID) != nil
        }
        if changed {
            persist()
        }
    }

    /// Toggles visibility for a calendar ID and persists the updated preference.
    func toggleCalendarVisibility(_ calendarID: String) {
        setCalendarHidden(calendarID, hidden: !isCalendarHidden(calendarID))
    }

    /// Returns filtered busy calendar events respecting persisted `hiddenCalendarIDs`.
    func visibleBusyEvents(from events: [CalendarEvent]) -> [CalendarEvent] {
        DayTimelineEngine.filteredBusyEvents(
            from: events,
            hiddenCalendarIDs: hiddenCalendarIDs
        )
    }

    /// Returns the timed events shown on the ribbon, including events marked free.
    func visibleRibbonEvents(from events: [CalendarEvent]) -> [CalendarEvent] {
        DayTimelineEngine.filteredRibbonEvents(from: events, hiddenCalendarIDs: hiddenCalendarIDs)
    }
}
