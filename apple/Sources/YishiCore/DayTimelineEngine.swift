import Foundation

/// Pure deterministic engine powering the zero-modal scrollable calendar ribbon,
/// frameless ghost Pomodoro conflict slices, readout visibility, and Braun 60-minute dial meeting arcs.
public enum DayTimelineEngine {
    public static let defaultStartHour: Int = 6
    public static let defaultEndHour: Int = 24
    public static let ribbonVisibleHours: Double = 4.4
    public static let ribbonAnchorRatio: Double = 0.30
    public static let nowAnchorToleranceSeconds: TimeInterval = 180
    public static let dialHorizonMinutes: Double = 60.0
    public static let dialSnapToleranceMinutes: Double = 2.0

    /// Projects the timestamp under the ribbon anchor into a scroll offset for the current viewport.
    public struct RibbonScrollLayout: Equatable {
        public let viewportWidth: Double
        public let bounds: ClosedRange<Date>
        public var pointsPerSecond: Double { viewportWidth / (DayTimelineEngine.ribbonVisibleHours * 3600) }
        public var anchorX: Double { viewportWidth * DayTimelineEngine.ribbonAnchorRatio }

        private var duration: TimeInterval { bounds.upperBound.timeIntervalSince(bounds.lowerBound) }

        public init(viewportWidth: Double, bounds: ClosedRange<Date>) {
            self.viewportWidth = max(160, viewportWidth)
            self.bounds = bounds
        }

        public func offset(for date: Date) -> Double {
            min(duration, max(0, date.timeIntervalSince(bounds.lowerBound))) * pointsPerSecond
        }

        public func date(atOffset offset: Double) -> Date {
            bounds.lowerBound.addingTimeInterval(min(duration, max(0, offset / pointsPerSecond)))
        }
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

    /// Computes exact disjoint overlap slices where `[windowStart, windowStart + durationSeconds)`
    /// intersects busy calendar intervals, used to render conflict hatching strictly on overlap slices.
    public static func conflictOverlapIntervals(
        for windowStart: Date,
        durationSeconds: TimeInterval,
        busyEvents: [CalendarEvent],
        hiddenCalendarIDs: Set<String> = []
    ) -> [DateInterval] {
        let safeDuration = max(60, durationSeconds)
        let windowEnd = windowStart.addingTimeInterval(safeDuration)
        let filteredBusy = filteredBusyEvents(from: busyEvents, hiddenCalendarIDs: hiddenCalendarIDs)
        let mergedBusy = mergedBusyIntervals(from: filteredBusy)

        return mergedBusy.compactMap { interval in
            let start = max(windowStart, interval.start)
            let end = min(windowEnd, interval.end)
            guard end > start else { return nil }
            return DateInterval(start: start, end: end)
        }
    }

    /// Returns true when the scrollable ribbon's inspection anchor rests within 180s of `now`.
    public static func isAnchoredNearNow(
        inspectStart: Date,
        now: Date
    ) -> Bool {
        abs(inspectStart.timeIntervalSince(now)) <= nowAnchorToleranceSeconds
    }

    /// Floating readout visibility rule: hidden when resting at `Now` with no collision;
    /// visible automatically when scrolled away from `Now` OR when colliding with a busy meeting.
    public static func shouldShowFloatingReadout(
        inspectStart: Date,
        now: Date,
        evaluation: LoupeWindowEvaluation
    ) -> Bool {
        if !isAnchoredNearNow(inspectStart: inspectStart, now: now) {
            return true
        }
        if case .conflict = evaluation {
            return true
        }
        return false
    }

    /// Projects busy calendar intervals overlapping `[now, now + 60m]` onto the Braun dial's
    /// `0...60` minute outer ring, computing exact overlap arcs, pre-meeting buffer, and snap boundary.
    public static func dialMeetingSnapshot(
        now: Date,
        selectedDurationSeconds: TimeInterval,
        busyEvents: [CalendarEvent],
        hiddenCalendarIDs: Set<String> = []
    ) -> DialMeetingBoundarySnapshot {
        let horizonSeconds = dialHorizonMinutes * 60.0
        let horizonEnd = now.addingTimeInterval(horizonSeconds)
        let clampedSelectedSeconds = max(0, min(horizonSeconds, selectedDurationSeconds))
        let selectedMinutes = clampedSelectedSeconds / 60.0
        let windowEnd = now.addingTimeInterval(clampedSelectedSeconds)
        let filteredBusy = filteredBusyEvents(from: busyEvents, hiddenCalendarIDs: hiddenCalendarIDs)
        let arcs = projectDialArcs(now: now, selectedMinutes: selectedMinutes, filteredBusy: filteredBusy)

        let upcomingWithinHorizon = filteredBusy.first { $0.startDate > now && $0.startDate <= horizonEnd }
        let nearestBoundaryMinute: Int? = upcomingWithinHorizon.flatMap { event in
            let flooredMinute = Int((event.startDate.timeIntervalSince(now) / 60.0).rounded(.down))
            return (PomodoroEngine.minFocusDurationMinutes...PomodoroEngine.maxFocusDurationMinutes)
                .contains(flooredMinute) ? flooredMinute : nil
        }

        if clampedSelectedSeconds > 0,
           let colliding = earliestCollision(start: now, end: windowEnd, busyEvents: filteredBusy) {
            let overlapSeconds = min(windowEnd, colliding.endDate).timeIntervalSince(max(now, colliding.startDate))
            let overlapMinutes = max(1, Int((overlapSeconds / 60.0).rounded()))
            return DialMeetingBoundarySnapshot(
                horizonMinutes: dialHorizonMinutes,
                selectedMinutes: selectedMinutes,
                meetingArcs: arcs,
                nearestBoundaryMinute: nearestBoundaryMinute,
                nearestMeetingTitle: upcomingWithinHorizon?.title ?? colliding.title,
                collidingMeetingTitle: colliding.title,
                overlapMinutes: overlapMinutes,
                bufferMinutesBeforeMeeting: nil
            )
        }

        let nextWithinHorizon = filteredBusy.first { $0.startDate >= windowEnd && $0.startDate <= horizonEnd }
        let bufferMinutes = nextWithinHorizon.map { event in
            max(0, Int((event.startDate.timeIntervalSince(windowEnd) / 60.0).rounded(.down)))
        }

        return DialMeetingBoundarySnapshot(
            horizonMinutes: dialHorizonMinutes,
            selectedMinutes: selectedMinutes,
            meetingArcs: arcs,
            nearestBoundaryMinute: nearestBoundaryMinute,
            nearestMeetingTitle: nextWithinHorizon?.title ?? upcomingWithinHorizon?.title,
            collidingMeetingTitle: nil,
            overlapMinutes: 0,
            bufferMinutesBeforeMeeting: bufferMinutes
        )
    }

    private static func projectDialArcs(
        now: Date,
        selectedMinutes: Double,
        filteredBusy: [CalendarEvent]
    ) -> [DialMeetingArc] {
        filteredBusy.compactMap { event in
            let startMin = max(0, event.startDate.timeIntervalSince(now) / 60.0)
            let endMin = min(dialHorizonMinutes, event.endDate.timeIntervalSince(now) / 60.0)
            guard endMin > startMin else { return nil }

            let overlapEnd = min(selectedMinutes, endMin)
            let hasOverlap = selectedMinutes > startMin && overlapEnd > startMin
            return DialMeetingArc(
                id: event.id,
                title: event.title,
                startMinute: startMin,
                endMinute: endMin,
                overlapStartMinute: hasOverlap ? startMin : nil,
                overlapEndMinute: hasOverlap ? overlapEnd : nil
            )
        }
    }

    /// Gently snaps a dragged dial duration (`5m...60m`) to the pre-meeting boundary when within
    /// `+/-snapToleranceMinutes`, while allowing the user to pull past smoothly outside that zone.
    public static func snappedDialMinutes(
        rawMinutes: Double,
        boundaryMinute: Int?,
        minMinutes: Int = PomodoroEngine.minFocusDurationMinutes,
        maxMinutes: Int = PomodoroEngine.maxFocusDurationMinutes,
        snapToleranceMinutes: Double = dialSnapToleranceMinutes
    ) -> DialSnapResult {
        let clampedRaw = min(Double(maxMinutes), max(Double(minMinutes), rawMinutes))
        if let boundaryMinute,
           boundaryMinute >= minMinutes,
           boundaryMinute <= maxMinutes,
           abs(clampedRaw - Double(boundaryMinute)) <= snapToleranceMinutes {
            return DialSnapResult(minutes: boundaryMinute, snappedToBoundary: true)
        }
        let rounded = min(maxMinutes, max(minMinutes, Int(clampedRaw.rounded())))
        return DialSnapResult(minutes: rounded, snappedToBoundary: false)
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
