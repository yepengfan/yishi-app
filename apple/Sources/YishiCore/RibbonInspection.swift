import Foundation

public struct RibbonInspection: Equatable, Sendable {
    public enum InfoLine: Equatable, Sendable {
        case hidden
        case range(DateInterval)
        case conflict(meetingTitle: String, startMinute: Int)

        public var isConflict: Bool {
            if case .conflict = self { return true }
            return false
        }

        public func text(calendar: Calendar = .current) -> String {
            switch self {
            case .hidden:
                return ""
            case .range(let window):
                return Self.formatRange(window, calendar: calendar)
            case .conflict(let meetingTitle, _):
                return "撞会 · \(meetingTitle)"
            }
        }

        public func accessibilityValue(minutes: Int) -> String {
            let duration = "\(minutes) 分钟"
            switch self {
            case .hidden:
                return duration
            case .range:
                return "\(duration)，\(text())"
            case .conflict(let title, let minute):
                return "\(duration)，第 \(minute) 分钟撞会 \(title)"
            }
        }

        private static func formatRange(_ window: DateInterval, calendar: Calendar) -> String {
            func time(_ date: Date) -> String {
                String(format: "%02d:%02d", calendar.component(.hour, from: date), calendar.component(.minute, from: date))
            }
            return "\(time(window.start))-\(time(window.end))"
        }
    }

    public let window: DateInterval
    public let infoLine: InfoLine
    public let overlapSlices: [DateInterval]
    public let showsReturnToNow: Bool

    public var start: Date { window.start }
}

extension DayTimelineEngine {
    public static func returnButtonVisibility(wasVisible: Bool, isAway: Bool, isSettled: Bool) -> Bool {
        isSettled ? isAway : wasVisible
    }

    public static func ribbonInspection(
        inspectStart: Date,
        durationSeconds: TimeInterval,
        now: Date,
        busyEvents: [CalendarEvent]
    ) -> RibbonInspection {
        let away = !isAnchoredNearNow(inspectStart: inspectStart, now: now)
        let window = DateInterval(start: away ? inspectStart : now, duration: max(60, durationSeconds))
        let filtered = filteredBusyEvents(from: busyEvents, hiddenCalendarIDs: [])
        let infoLine: RibbonInspection.InfoLine
        if !isPastWindow(endingAt: window.end, now: now),
           let meeting = largestOverlapMeeting(in: window, busyEvents: filtered) {
            let startMinute = max(0, Int((meeting.startDate.timeIntervalSince(window.start) / 60).rounded()))
            infoLine = .conflict(meetingTitle: meeting.title, startMinute: startMinute)
        } else {
            infoLine = away ? .range(window) : .hidden
        }
        return RibbonInspection(
            window: window,
            infoLine: infoLine,
            overlapSlices: conflictOverlapIntervals(in: window, busyEvents: filtered),
            showsReturnToNow: away
        )
    }

    private static func largestOverlapMeeting(in window: DateInterval, busyEvents: [CalendarEvent]) -> CalendarEvent? {
        var largestOverlap: TimeInterval = 0
        var meeting: CalendarEvent?
        for event in busyEvents {
            let interval = DateInterval(start: event.startDate, end: event.endDate)
            if let overlap = window.intersection(with: interval), overlap.duration > largestOverlap {
                largestOverlap = overlap.duration
                meeting = event
            }
        }
        return meeting
    }
}
