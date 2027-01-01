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
                return FocusText.timeRange(window.start, window.end, calendar: calendar)
            case .conflict(let meetingTitle, _):
                return String(localized: "Meeting conflict · \(meetingTitle)", bundle: .module)
            }
        }

        public func accessibilityValue(minutes: Int) -> String {
            let duration = FocusText.minutes(minutes)
            switch self {
            case .hidden:
                return duration
            case .range:
                return String(localized: "\(duration), \(text())", bundle: .module)
            case .conflict(let title, let minute):
                return String(localized: "\(duration), meeting conflict at minute \(minute): \(title)", bundle: .module)
            }
        }
    }

    public let window: DateInterval
    public let infoLine: InfoLine
    public let overlapSlices: [DateInterval]
    public let showsReturnToNow: Bool
    /// The whole minutes before the first meeting in the way, or nil when no shorter timer avoids it.
    public let fittingMinutes: Int?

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
            showsReturnToNow: away,
            fittingMinutes: infoLine.isConflict ? fittingMinutes(in: window, busyEvents: filtered) : nil
        )
    }

    private static func fittingMinutes(in window: DateInterval, busyEvents: [CalendarEvent]) -> Int? {
        let start = busyEvents
            .filter { $0.startDate < window.end && $0.endDate > window.start }
            .map(\.startDate)
            .min()
        guard let start else { return nil }
        let minutes = Int((start.timeIntervalSince(window.start) / 60).rounded(.down))
        return minutes >= PomodoroEngine.minFocusDurationMinutes ? minutes : nil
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
