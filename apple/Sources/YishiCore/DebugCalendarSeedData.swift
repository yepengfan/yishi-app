#if DEBUG
import Foundation

/// Deterministic debug-only calendar provider enabled strictly behind `--seed-demo`.
/// Anchors realistic Google and iCloud events relative to `anchorNow`, including
/// the architecture review that conflicts with the default 25-minute Focus dial.
public struct DebugCalendarProvider: CalendarSourceProvider, Sendable {
    public static let googleWorkCalendarID = "demo-cal-google-work"
    public static let applePersonalCalendarID = "demo-cal-apple-personal"
    public static let appleHolidaysCalendarID = "demo-cal-apple-holidays"

    private let anchorNow: Date

    public init(anchorNow: Date = Date()) {
        self.anchorNow = anchorNow
    }

    public var authorizationState: CalendarAuthorizationState {
        .fullAccess
    }

    public func requestAccess() async -> CalendarAuthorizationState {
        .fullAccess
    }

    public func fetchCalendars() async -> [CalendarDescriptor] {
        [
            CalendarDescriptor(
                id: Self.googleWorkCalendarID,
                title: "Work",
                accountName: "Google",
                sourceKind: .google
            ),
            CalendarDescriptor(
                id: Self.applePersonalCalendarID,
                title: "个人日程",
                accountName: "iCloud",
                sourceKind: .apple
            ),
            CalendarDescriptor(
                id: Self.appleHolidaysCalendarID,
                title: "中国节假日",
                accountName: "iCloud",
                sourceKind: .apple
            )
        ]
    }

    public func fetchEvents(in range: ClosedRange<Date>) async -> [CalendarEvent] {
        let events = makeWorkEvents(base: anchorNow) + makePersonalAndHolidayEvents(base: anchorNow)
        return events.filter { $0.endDate > range.lowerBound && $0.startDate < range.upperBound }
    }

    private func makeWorkEvents(base: Date) -> [CalendarEvent] {
        [
            CalendarEvent(
                id: "demo-evt-standup",
                externalUID: "demo-uid-standup",
                title: "晨会 Standup",
                startDate: base.addingTimeInterval(-105 * 60),
                endDate: base.addingTimeInterval(-85 * 60),
                isAllDay: false,
                availability: .busy,
                participationStatus: .accepted,
                calendarID: Self.googleWorkCalendarID,
                calendarTitle: "Work",
                accountName: "Google",
                sourceKind: .google
            ),
            CalendarEvent(
                id: "demo-evt-arch-review",
                externalUID: "demo-uid-arch-review",
                title: "产品架构评审会",
                startDate: base.addingTimeInterval(10 * 60),
                endDate: base.addingTimeInterval(55 * 60),
                isAllDay: false,
                availability: .busy,
                participationStatus: .accepted,
                calendarID: Self.googleWorkCalendarID,
                calendarTitle: "Work",
                accountName: "Google",
                sourceKind: .google
            ),
            CalendarEvent(
                id: "demo-evt-1on1",
                externalUID: "demo-uid-1on1",
                title: "1:1 Sync",
                startDate: base.addingTimeInterval(145 * 60),
                endDate: base.addingTimeInterval(175 * 60),
                isAllDay: false,
                availability: .busy,
                participationStatus: .accepted,
                calendarID: Self.googleWorkCalendarID,
                calendarTitle: "Work",
                accountName: "Google",
                sourceKind: .google
            )
        ]
    }

    private func makePersonalAndHolidayEvents(base: Date) -> [CalendarEvent] {
        let dayStart = Calendar.current.startOfDay(for: base)
        return [
            CalendarEvent(
                id: "demo-evt-holiday-reminder",
                externalUID: "demo-uid-holiday-reminder",
                title: "节假日排班核对",
                startDate: base.addingTimeInterval(195 * 60),
                endDate: base.addingTimeInterval(225 * 60),
                isAllDay: false,
                availability: .busy,
                participationStatus: .accepted,
                calendarID: Self.appleHolidaysCalendarID,
                calendarTitle: "中国节假日",
                accountName: "iCloud",
                sourceKind: .apple
            ),
            CalendarEvent(
                id: "demo-evt-design-critique",
                externalUID: "demo-uid-design-critique",
                title: "Design Critique",
                startDate: base.addingTimeInterval(255 * 60),
                endDate: base.addingTimeInterval(300 * 60),
                isAllDay: false,
                availability: .busy,
                participationStatus: .accepted,
                calendarID: Self.applePersonalCalendarID,
                calendarTitle: "个人日程",
                accountName: "iCloud",
                sourceKind: .apple
            ),
            CalendarEvent(
                id: "demo-evt-all-day-holiday",
                externalUID: "demo-uid-all-day-holiday",
                title: "架构迭代周",
                startDate: dayStart,
                endDate: dayStart.addingTimeInterval(24 * 3600),
                isAllDay: true,
                availability: .free,
                participationStatus: .accepted,
                calendarID: Self.appleHolidaysCalendarID,
                calendarTitle: "中国节假日",
                accountName: "iCloud",
                sourceKind: .apple
            )
        ]
    }
}
#endif
