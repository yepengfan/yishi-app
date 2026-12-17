#if DEBUG
import Foundation

/// Calendar fixtures scoped to the Schedule proof and UI tests.
public struct DebugScheduleCalendarProvider: CalendarSourceProvider {
    private let now: Date
    private let includesMarkerOverlap: Bool

    public init(now: Date, includesMarkerOverlap: Bool = false) {
        self.now = now
        self.includesMarkerOverlap = includesMarkerOverlap
    }

    public var authorizationState: CalendarAuthorizationState { .fullAccess }

    public func requestAccess() async -> CalendarAuthorizationState { .fullAccess }

    public func fetchCalendars() async -> [CalendarDescriptor] {
        await DebugCalendarProvider(anchorNow: now).fetchCalendars()
    }

    public func fetchEvents(in range: ClosedRange<Date>) async -> [CalendarEvent] {
        let events = includesMarkerOverlap ? [
            event("marker-overlap", title: "Reading fixture", offset: -4, minutes: 120)
        ] : [
            event("past", title: String(localized: "Design Critique", bundle: .module), offset: -1475, minutes: 45),
            event("review", title: String(localized: "Product Architecture Review", bundle: .module), offset: -48, minutes: 35),
            event("free", title: String(localized: "Lunch", bundle: .module), offset: -12, minutes: 32, isFree: true),
            event("tomorrow", title: String(localized: "Morning Standup", bundle: .module), offset: 1410, minutes: 30)
        ]
        return events.filter { $0.endDate > range.lowerBound && $0.startDate < range.upperBound }
    }

    public func fetchDetails(for event: CalendarEvent) async -> CalendarEventDetails? {
        guard event.id == "free", event.calendarID == DebugCalendarProvider.applePersonalCalendarID else { return nil }
        return CalendarEventDetails(
            recurrence: .interval(.daily, count: 1),
            location: String(localized: "Demo Library", bundle: .module),
            notes: String(localized: "schedule-event.demo-notes", bundle: .module)
        )
    }

    private func event(_ id: String, title: String, offset: Double, minutes: Double, isFree: Bool = false) -> CalendarEvent {
        let start = now.addingTimeInterval(offset * 60)
        return CalendarEvent(
            id: id, title: title, startDate: start, endDate: start.addingTimeInterval(minutes * 60),
            availability: isFree ? .free : .busy, participationStatus: .accepted,
            calendarID: isFree ? DebugCalendarProvider.applePersonalCalendarID : DebugCalendarProvider.googleWorkCalendarID,
            calendarTitle: isFree ? String(localized: "Personal Calendar", bundle: .module)
                : String(localized: "Work", bundle: .module),
            accountName: isFree ? "iCloud" : "Google", sourceKind: isFree ? .apple : .google
        )
    }
}
#endif
