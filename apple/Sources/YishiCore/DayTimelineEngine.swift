import Foundation

/// Pure deterministic engine powering the calendar-aware focus ribbon, loupe evaluation,
/// free slot calculation, readout visibility, and Option A release collapse rules.
public enum DayTimelineEngine {
    public static let defaultStartHour: Int = 6
    public static let defaultEndHour: Int = 24
    public static let idleVisibleHours: Double = 6.0
    public static let idlePastHours: Double = 2.0
    public static let idleFutureHours: Double = 4.0
    public static let expandedVisibleHours: Double = 3.5
    public static let expandedCaliperAnchorRatio: Double = 0.34
    public static let autoCollapseToleranceSeconds: TimeInterval = 180

    /// Returns the idle 6-hour rolling window (`2h` past + `4h` future) around `now`.
    public static func idleWindowBounds(around now: Date) -> ClosedRange<Date> {
        let lower = now.addingTimeInterval(-idlePastHours * 3600)
        let upper = now.addingTimeInterval(idleFutureHours * 3600)
        return lower...upper
    }

    /// Computes visible day bounds (`06:00` to `24:00` local calendar day by default),
    /// expanding earlier (clamped to local `00:00`) if sessions, events, or `now` precede `06:00`.
    public static func dayBounds(
        for referenceDate: Date,
        events: [CalendarEvent],
        sessions: [FocusSession],
        calendar: Calendar = .current
    ) -> ClosedRange<Date> {
        let startOfDay = calendar.startOfDay(for: referenceDate)
        let defaultStart = calendar.date(byAdding: .hour, value: defaultStartHour, to: startOfDay)
            ?? startOfDay.addingTimeInterval(TimeInterval(defaultStartHour * 3600))
        let dayEnd = calendar.date(byAdding: .hour, value: defaultEndHour, to: startOfDay)
            ?? startOfDay.addingTimeInterval(TimeInterval(defaultEndHour * 3600))

        var earliestRelevant = defaultStart
        if referenceDate < earliestRelevant {
            earliestRelevant = max(startOfDay, referenceDate)
        }

        for event in events where !event.isAllDay && event.endDate > startOfDay && event.startDate < dayEnd {
            let clampedStart = max(startOfDay, event.startDate)
            if clampedStart < earliestRelevant {
                earliestRelevant = clampedStart
            }
        }

        for session in sessions where session.endedAt > startOfDay && session.startedAt < dayEnd {
            let clampedStart = max(startOfDay, session.startedAt)
            if clampedStart < earliestRelevant {
                earliestRelevant = clampedStart
            }
        }

        let earliestHour = calendar.component(.hour, from: earliestRelevant)
        let resolvedStart = calendar.date(byAdding: .hour, value: earliestHour, to: startOfDay) ?? startOfDay
        return resolvedStart...dayEnd
    }

    /// Filters out hidden calendars, all-day events, free availability, declined invites,
    /// and zero/negative duration intervals, sorted deterministically by start time.
    public static func filteredBusyEvents(
        from events: [CalendarEvent],
        hiddenCalendarIDs: Set<String>
    ) -> [CalendarEvent] {
        events
            .filter { event in
                !hiddenCalendarIDs.contains(event.calendarID) &&
                    !event.isAllDay &&
                    event.availability != .free &&
                    event.participationStatus != .declined &&
                    event.endDate > event.startDate
            }
            .sorted { lhs, rhs in
                if lhs.startDate != rhs.startDate {
                    return lhs.startDate < rhs.startDate
                }
                if lhs.endDate != rhs.endDate {
                    return lhs.endDate < rhs.endDate
                }
                if lhs.title != rhs.title {
                    return lhs.title < rhs.title
                }
                return lhs.id < rhs.id
            }
    }

    /// Merges overlapping or adjacent positive-duration busy intervals into sorted disjoint spans.
    public static func mergedBusyIntervals(from events: [CalendarEvent]) -> [DateInterval] {
        let valid = events
            .filter { $0.endDate > $0.startDate }
            .sorted { lhs, rhs in
                if lhs.startDate != rhs.startDate {
                    return lhs.startDate < rhs.startDate
                }
                return lhs.endDate < rhs.endDate
            }

        var merged: [DateInterval] = []
        merged.reserveCapacity(valid.count)

        for event in valid {
            let interval = DateInterval(start: event.startDate, end: event.endDate)
            if let last = merged.last, interval.start <= last.end {
                let combinedEnd = max(last.end, interval.end)
                merged[merged.count - 1] = DateInterval(start: last.start, end: combinedEnd)
            } else {
                merged.append(interval)
            }
        }

        return merged
    }

    /// Computes contiguous free focus slots between `now` and `dayEnd` around `busyEvents`.
    public static func freeFocusSlots(
        from now: Date,
        dayEnd: Date,
        busyEvents: [CalendarEvent],
        minimumMinutes: Int = 1
    ) -> [FreeFocusSlot] {
        guard dayEnd > now else { return [] }
        let minSeconds = TimeInterval(max(1, minimumMinutes) * 60)
        let mergedBusy = mergedBusyIntervals(from: busyEvents)

        var cursor = now
        var slots: [FreeFocusSlot] = []

        for interval in mergedBusy {
            guard interval.end > cursor else { continue }
            guard interval.start < dayEnd else { break }

            let clampedStart = max(cursor, interval.start)
            if clampedStart.timeIntervalSince(cursor) >= minSeconds {
                slots.append(FreeFocusSlot(startDate: cursor, endDate: clampedStart))
            }
            cursor = max(cursor, min(dayEnd, interval.end))
            if cursor >= dayEnd {
                break
            }
        }

        if dayEnd.timeIntervalSince(cursor) >= minSeconds {
            slots.append(FreeFocusSlot(startDate: cursor, endDate: dayEnd))
        }

        return slots
    }

    /// Evaluates a candidate focus window `[start, start + durationSeconds)` against
    /// past sessions, busy calendar events, and remaining buffer until the next event.
    public static func evaluateWindow(
        start: Date,
        durationSeconds: TimeInterval,
        now: Date,
        busyEvents: [CalendarEvent],
        sessions: [FocusSession],
        hiddenCalendarIDs: Set<String> = [],
        pastToleranceSeconds: TimeInterval = 5
    ) -> LoupeWindowEvaluation {
        let safeDuration = max(60, durationSeconds)
        let end = start.addingTimeInterval(safeDuration)
        let filteredBusy = filteredBusyEvents(from: busyEvents, hiddenCalendarIDs: hiddenCalendarIDs)

        if end <= now.addingTimeInterval(pastToleranceSeconds) {
            return evaluatePastWindow(
                start: start,
                end: end,
                busyEvents: filteredBusy,
                sessions: sessions
            )
        }

        if let colliding = earliestCollision(start: start, end: end, busyEvents: filteredBusy) {
            let overlapSeconds = min(end, colliding.endDate).timeIntervalSince(max(start, colliding.startDate))
            let overlapMinutes = max(1, Int((overlapSeconds / 60.0).rounded()))
            let accountLabel = resolvedAccountLabel(for: colliding)
            return .conflict(
                eventTitle: colliding.title,
                accountLabel: accountLabel,
                overlapMinutes: overlapMinutes
            )
        }

        if let nextEvent = filteredBusy.first(where: { $0.startDate >= end }) {
            let bufferSeconds = max(0, nextEvent.startDate.timeIntervalSince(end))
            let bufferMinutes = Int((bufferSeconds / 60.0).rounded())
            return .free(bufferMinutesAfter: bufferMinutes, nextEventStart: nextEvent.startDate)
        }

        return .free(bufferMinutesAfter: nil, nextEventStart: nil)
    }

    /// Locked readout visibility rule: hidden when collapsed AND not conflicting;
    /// visible whenever expanded or when a conflict occurs.
    public static func shouldShowReadout(
        isExpanded: Bool,
        evaluation: LoupeWindowEvaluation
    ) -> Bool {
        if isExpanded {
            return true
        }
        if case .conflict = evaluation {
            return true
        }
        return false
    }

    /// Locked Option A release rule: auto-collapse when released within 180 seconds of `now`;
    /// remain expanded when scrolled away to inspect another part of the day.
    public static func shouldAutoCollapseOnRelease(
        inspectStart: Date,
        now: Date
    ) -> Bool {
        abs(inspectStart.timeIntervalSince(now)) <= autoCollapseToleranceSeconds
    }

    private static func evaluatePastWindow(
        start: Date,
        end: Date,
        busyEvents: [CalendarEvent],
        sessions: [FocusSession]
    ) -> LoupeWindowEvaluation {
        let bestSession = sessions
            .compactMap { session -> (session: FocusSession, overlap: TimeInterval)? in
                let overlap = min(end, session.endedAt).timeIntervalSince(max(start, session.startedAt))
                return overlap > 0 ? (session, overlap) : nil
            }
            .max { lhs, rhs in
                if lhs.overlap != rhs.overlap {
                    return lhs.overlap < rhs.overlap
                }
                return lhs.session.endedAt < rhs.session.endedAt
            }?
            .session

        if let bestSession {
            return .past(matchedSession: bestSession, matchedEventTitle: nil)
        }

        let bestEvent = busyEvents
            .compactMap { event -> (event: CalendarEvent, overlap: TimeInterval)? in
                let overlap = min(end, event.endDate).timeIntervalSince(max(start, event.startDate))
                return overlap > 0 ? (event, overlap) : nil
            }
            .max { lhs, rhs in
                if lhs.overlap != rhs.overlap {
                    return lhs.overlap < rhs.overlap
                }
                return lhs.event.startDate > rhs.event.startDate
            }?
            .event

        return .past(matchedSession: nil, matchedEventTitle: bestEvent?.title)
    }

    private static func earliestCollision(
        start: Date,
        end: Date,
        busyEvents: [CalendarEvent]
    ) -> CalendarEvent? {
        busyEvents.first { event in
            min(end, event.endDate) > max(start, event.startDate)
        }
    }

    private static func resolvedAccountLabel(for event: CalendarEvent) -> String? {
        let trimmedAccount = event.accountName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedAccount.isEmpty {
            return trimmedAccount
        }
        let trimmedCalendar = event.calendarTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedCalendar.isEmpty ? nil : trimmedCalendar
    }
}
