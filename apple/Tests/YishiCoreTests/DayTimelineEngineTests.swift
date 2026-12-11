import Foundation
import Testing
@testable import YishiCore

@Suite("DayTimelineEngine & CalendarModels")
struct DayTimelineEngineTests {
    private static let fixedCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    private func makeDate(hour: Int, minute: Int = 0, second: Int = 0) -> Date {
        let components = DateComponents(
            timeZone: Self.fixedCalendar.timeZone,
            year: 2026,
            month: 12,
            day: 9,
            hour: hour,
            minute: minute,
            second: second
        )
        return Self.fixedCalendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    private func makeEvent(
        id: String = "evt-1",
        externalUID: String? = nil,
        title: String = "Team Sync",
        startHour: Int,
        startMinute: Int = 0,
        endHour: Int,
        endMinute: Int = 0,
        isAllDay: Bool = false,
        availability: CalendarAvailability = .busy,
        participationStatus: CalendarParticipationStatus = .accepted,
        calendarID: String = "cal-google",
        calendarTitle: String = "Work",
        accountName: String = "Google",
        sourceKind: CalendarSourceKind = .google
    ) -> CalendarEvent {
        CalendarEvent(
            id: id,
            externalUID: externalUID,
            title: title,
            startDate: makeDate(hour: startHour, minute: startMinute),
            endDate: makeDate(hour: endHour, minute: endMinute),
            isAllDay: isAllDay,
            availability: availability,
            participationStatus: participationStatus,
            calendarID: calendarID,
            calendarTitle: calendarTitle,
            accountName: accountName,
            sourceKind: sourceKind
        )
    }

    @Test("Filters hidden calendars, all-day, free, declined, and non-positive intervals")
    func filtersNonBlockingEvents() {
        let events = [
            makeEvent(id: "keep", title: "Architecture Review", startHour: 14, endHour: 15),
            makeEvent(id: "hidden", title: "Holiday", startHour: 14, endHour: 15, calendarID: "cal-hidden"),
            makeEvent(id: "allday", title: "All Day", startHour: 0, endHour: 23, isAllDay: true),
            makeEvent(id: "free", title: "Free Block", startHour: 15, endHour: 16, availability: .free),
            makeEvent(id: "declined", title: "Declined", startHour: 16, endHour: 17, participationStatus: .declined),
            makeEvent(id: "zero", title: "Zero", startHour: 17, endHour: 17),
            makeEvent(id: "negative", title: "Inverted", startHour: 18, endHour: 17)
        ]

        let filtered = DayTimelineEngine.filteredBusyEvents(
            from: events,
            hiddenCalendarIDs: ["cal-hidden"]
        )

        #expect(filtered.map(\.id) == ["keep"])
    }

    @Test("Shows a free 18:00 Google event without marking it busy")
    @MainActor
    func showsFreeGoogleEventInRibbon() throws {
        let dates = ISO8601DateFormatter()
        let now = try #require(dates.date(from: "2026-12-11T16:32:00+10:00"))
        let start = try #require(dates.date(from: "2026-12-11T18:00:00+10:00"))
        let end = try #require(dates.date(from: "2026-12-11T19:00:00+10:00"))
        let event = CalendarEvent(
            id: "event-1800",
            externalUID: "unique-event-1800",
            title: "Optional event",
            startDate: start,
            endDate: end,
            isAllDay: false,
            availability: .free,
            participationStatus: .accepted,
            calendarID: "cal-google",
            calendarTitle: "Personal",
            accountName: "Google",
            sourceKind: .google
        )
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        #expect(engine.visibleRibbonEvents(from: [event]) == [event])
        #expect(engine.visibleBusyEvents(from: [event]).isEmpty)

        engine.setCalendarHidden(event.calendarID, hidden: true)
        #expect(engine.visibleRibbonEvents(from: [event]).isEmpty)
    }

    @Test("Merges overlapping and touching busy intervals into disjoint spans")
    func mergesOverlappingBusyIntervals() {
        let events = [
            makeEvent(id: "e1", startHour: 10, startMinute: 0, endHour: 11, endMinute: 0),
            makeEvent(id: "e2", startHour: 10, startMinute: 30, endHour: 11, endMinute: 30),
            makeEvent(id: "e3", startHour: 11, startMinute: 30, endHour: 12, endMinute: 0),
            makeEvent(id: "e4", startHour: 14, startMinute: 0, endHour: 15, endMinute: 0)
        ]

        let merged = DayTimelineEngine.mergedBusyIntervals(from: events)
        #expect(merged.count == 2)
        #expect(merged[0].start == makeDate(hour: 10, minute: 0))
        #expect(merged[0].end == makeDate(hour: 12, minute: 0))
        #expect(merged[1].start == makeDate(hour: 14, minute: 0))
        #expect(merged[1].end == makeDate(hour: 15, minute: 0))
    }

    @Test("Computes free focus slots from Now through end of day")
    func computesFreeFocusSlots() {
        let now = makeDate(hour: 13, minute: 0)
        let dayEnd = makeDate(hour: 24, minute: 0)
        let events = [
            makeEvent(id: "m1", startHour: 13, startMinute: 35, endHour: 14, endMinute: 20),
            makeEvent(id: "m2", startHour: 15, startMinute: 25, endHour: 16, endMinute: 0)
        ]

        let slots = DayTimelineEngine.freeFocusSlots(
            from: now,
            dayEnd: dayEnd,
            busyEvents: events
        )

        #expect(slots.count == 3)
        #expect(slots[0].startDate == makeDate(hour: 13, minute: 0))
        #expect(slots[0].endDate == makeDate(hour: 13, minute: 35))
        #expect(slots[0].durationMinutes == 35)
        #expect(slots[1].durationMinutes == 65)
        #expect(slots[2].durationMinutes == 480)
    }

    @Test("Default day bounds span 06:00 to 24:00 and expand earlier for early sessions or events")
    func computesDayBoundsWithEarlyExpansion() {
        let now = makeDate(hour: 13, minute: 0)
        let defaultBounds = DayTimelineEngine.dayBounds(
            for: now,
            events: [],
            sessions: [],
            calendar: Self.fixedCalendar
        )
        #expect(defaultBounds.lowerBound == makeDate(hour: 6, minute: 0))
        #expect(defaultBounds.upperBound == makeDate(hour: 24, minute: 0))

        let earlySession = FocusSession(
            taskID: UUID(),
            taskTitle: "Early Deep Work",
            startedAt: makeDate(hour: 4, minute: 30),
            endedAt: makeDate(hour: 5, minute: 0),
            plannedSeconds: 1500,
            actualSeconds: 1500,
            outcome: .completed
        )
        let expandedBounds = DayTimelineEngine.dayBounds(
            for: now,
            events: [],
            sessions: [earlySession],
            calendar: Self.fixedCalendar
        )
        #expect(expandedBounds.lowerBound == makeDate(hour: 4, minute: 0))
        #expect(expandedBounds.upperBound == makeDate(hour: 24, minute: 0))
    }

    @Test("Evaluates free buffer and earliest conflict overlap accurately")
    func evaluatesFreeAndConflictLoupeWindows() {
        let now = makeDate(hour: 13, minute: 0)
        let meeting1 = makeEvent(
            id: "m1",
            title: "Product Architecture Review",
            startHour: 13,
            startMinute: 35,
            endHour: 14,
            endMinute: 20,
            accountName: "Google"
        )
        let meeting2 = makeEvent(
            id: "m2",
            title: "Secondary Overlap",
            startHour: 13,
            startMinute: 40,
            endHour: 14,
            endMinute: 0,
            accountName: "iCloud"
        )

        let freeEval = DayTimelineEngine.evaluateWindow(
            start: now,
            durationSeconds: 25 * 60,
            now: now,
            busyEvents: [meeting1, meeting2],
            sessions: []
        )
        #expect(freeEval == .free(bufferMinutesAfter: 10, nextEventStart: meeting1.startDate))

        let conflictEval = DayTimelineEngine.evaluateWindow(
            start: now,
            durationSeconds: 45 * 60,
            now: now,
            busyEvents: [meeting2, meeting1],
            sessions: []
        )
        #expect(
            conflictEval == .conflict(
                eventTitle: "Product Architecture Review",
                accountLabel: "Google",
                overlapMinutes: 10
            )
        )
    }

    @Test("Evaluates past windows prioritizing Pomodoro session before past calendar events")
    func evaluatesPastLoupeWindows() {
        let now = makeDate(hour: 13, minute: 0)
        let pastMeeting = makeEvent(
            id: "past-m",
            title: "Morning Standup",
            startHour: 10,
            startMinute: 30,
            endHour: 11,
            endMinute: 0
        )
        let pastSession = FocusSession(
            taskID: UUID(),
            taskTitle: "DynamoDB Modeling",
            startedAt: makeDate(hour: 10, minute: 30),
            endedAt: makeDate(hour: 10, minute: 55),
            plannedSeconds: 1500,
            actualSeconds: 1500,
            outcome: .completed
        )

        let pastSessionEval = DayTimelineEngine.evaluateWindow(
            start: makeDate(hour: 10, minute: 30),
            durationSeconds: 25 * 60,
            now: now,
            busyEvents: [pastMeeting],
            sessions: [pastSession]
        )
        #expect(pastSessionEval == .past(matchedSession: pastSession, matchedEventTitle: nil))

        let pastEventOnlyEval = DayTimelineEngine.evaluateWindow(
            start: makeDate(hour: 10, minute: 30),
            durationSeconds: 25 * 60,
            now: now,
            busyEvents: [pastMeeting],
            sessions: []
        )
        #expect(pastEventOnlyEval == .past(matchedSession: nil, matchedEventTitle: "Morning Standup"))
    }

    @Test("Now anchor rule treats offsets within 180s as anchored at Now and farther offsets as scrolled")
    func nowAnchorToleranceRule() {
        let now = makeDate(hour: 13, minute: 0)

        #expect(DayTimelineEngine.isAnchoredNearNow(inspectStart: now, now: now))
        #expect(DayTimelineEngine.isAnchoredNearNow(inspectStart: now.addingTimeInterval(180), now: now))
        #expect(DayTimelineEngine.isAnchoredNearNow(inspectStart: now.addingTimeInterval(-180), now: now))
        #expect(!DayTimelineEngine.isAnchoredNearNow(inspectStart: now.addingTimeInterval(181), now: now))
        #expect(!DayTimelineEngine.isAnchoredNearNow(inspectStart: now.addingTimeInterval(-240), now: now))
    }

    @Test("CompositeCalendarAggregator merges and deduplicates by externalUID and fallback key")
    func deduplicatesAcrossProviders() async {
        let evtA = makeEvent(
            id: "a1",
            externalUID: "ical-uid-42",
            title: "Architecture Sync",
            startHour: 14,
            endHour: 15,
            accountName: "Google"
        )
        let evtADup = makeEvent(
            id: "a2",
            externalUID: "ical-uid-42",
            title: "Architecture Sync (iCloud)",
            startHour: 14,
            endHour: 15,
            accountName: "iCloud"
        )
        let evtB = makeEvent(
            id: "b1",
            externalUID: nil,
            title: "1:1 Check-in",
            startHour: 16,
            endHour: 16,
            endMinute: 30
        )
        let evtBDup = makeEvent(
            id: "b2",
            externalUID: nil,
            title: "  1:1 check-in ",
            startHour: 16,
            endHour: 16,
            endMinute: 30
        )

        let p1 = StubCalendarProvider(
            calendars: [
                CalendarDescriptor(id: "cal-g", title: "Work", accountName: "Google", sourceKind: .google)
            ],
            events: [evtA, evtB]
        )
        let p2 = StubCalendarProvider(
            calendars: [
                CalendarDescriptor(id: "cal-g", title: "Work", accountName: "Google", sourceKind: .google),
                CalendarDescriptor(id: "cal-a", title: "Personal", accountName: "iCloud", sourceKind: .apple)
            ],
            events: [evtADup, evtBDup]
        )

        let aggregator = CompositeCalendarAggregator(providers: [p1, p2])
        let calendars = await aggregator.fetchCalendars()
        let events = await aggregator.fetchEvents(in: makeDate(hour: 6)...makeDate(hour: 24))

        #expect(calendars.count == 2)
        #expect(events.count == 2)
        #expect(events.map(\.id) == ["a1", "b1"])
    }

    @Test("CompositeCalendarAggregator preserves distinct occurrences of a recurring event sharing externalUID")
    func preservesDistinctOccurrencesOfRecurringEvent() {
        let yesterdayEvening = CalendarEvent(
            id: "rec-daily",
            externalUID: "ical-recurring-daily-2000",
            title: "Daily Standup",
            startDate: makeDate(hour: 20).addingTimeInterval(-24 * 3600),
            endDate: makeDate(hour: 21).addingTimeInterval(-24 * 3600),
            calendarID: "cal-google",
            calendarTitle: "Work",
            accountName: "Google",
            sourceKind: .google
        )
        let todayEvening = CalendarEvent(
            id: "rec-daily",
            externalUID: "ical-recurring-daily-2000",
            title: "Daily Standup",
            startDate: makeDate(hour: 20),
            endDate: makeDate(hour: 21),
            calendarID: "cal-google",
            calendarTitle: "Work",
            accountName: "Google",
            sourceKind: .google
        )
        let todayEveningDuplicate = CalendarEvent(
            id: "rec-today-icloud",
            externalUID: "ical-recurring-daily-2000",
            title: "Daily Standup",
            startDate: makeDate(hour: 20),
            endDate: makeDate(hour: 21),
            calendarID: "cal-apple",
            calendarTitle: "Personal",
            accountName: "iCloud",
            sourceKind: .apple
        )

        let merged = CompositeCalendarAggregator.mergeEvents([
            yesterdayEvening,
            todayEvening,
            todayEveningDuplicate
        ])

        #expect(merged.count == 2)
        #expect(merged.map(\.id) == ["rec-daily", "rec-daily"])
        #expect(Set(merged.map(\.occurrenceID)).count == 2)
    }

    @MainActor
    @Test("FocusStoreSnapshot decodes legacy JSON without hiddenCalendarIDs and persists updates")
    func backwardCompatibleHiddenCalendarPersistence() throws {
        let legacyJSON = """
        {
          "selectedPresetMinutes": 25,
          "sessions": [],
          "tasks": []
        }
        """
        let data = Data(legacyJSON.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(FocusStoreSnapshot.self, from: data)
        #expect(decoded.hiddenCalendarIDs.isEmpty)

        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("yishi-cal-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("focus-store.json")
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let store = LocalFocusStore(fileURL: fileURL)
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: makeDate(hour: 13)), store: store)
        engine.setCalendarHidden("cal-holidays", hidden: true)
        #expect(engine.isCalendarHidden("cal-holidays"))

        let reloaded = PomodoroEngine(clock: ManualFocusClock(initialDate: makeDate(hour: 13)), store: store)
        #expect(reloaded.isCalendarHidden("cal-holidays"))
        reloaded.toggleCalendarVisibility("cal-holidays")
        #expect(!reloaded.isCalendarHidden("cal-holidays"))
    }

    #if DEBUG
    @Test("Debug calendar seed places the architecture review ten minutes ahead")
    func debugCalendarSeedMatchesDemoContract() async {
        let now = makeDate(hour: 13, minute: 0)
        let provider = DebugCalendarProvider(anchorNow: now)
        let calendars = await provider.fetchCalendars()
        let events = await provider.fetchEvents(in: makeDate(hour: 6)...makeDate(hour: 24))

        #expect(calendars.count >= 3)
        #expect(calendars.contains(where: { $0.sourceKind == .google }))
        #expect(calendars.contains(where: { $0.sourceKind == .apple }))

        let busy = DayTimelineEngine.filteredBusyEvents(from: events, hiddenCalendarIDs: [])
        let inspection = DayTimelineEngine.ribbonInspection(
            inspectStart: now,
            durationSeconds: FocusPreset.classic.seconds,
            now: now,
            busyEvents: busy
        )
        #expect(inspection.infoLine == .conflict(meetingTitle: "Product Architecture Review", startMinute: 10))
        #expect(inspection.overlapSlices == [DateInterval(start: now.addingTimeInterval(10 * 60), duration: 15 * 60)])
    }
    #endif
}

extension DayTimelineEngineTests {
    @Test("An elapsed window over a recorded meeting shows the time range without a live conflict")
    func pastInspectionInfo() {
        let now = makeDate(hour: 13)
        let past = makeEvent(
            title: "Standup", startHour: 12, startMinute: 40, endHour: 13
        )
        let start = makeDate(hour: 12, minute: 35, second: 5)
        let inspection = DayTimelineEngine.ribbonInspection(
            inspectStart: start,
            durationSeconds: 25 * 60,
            now: now,
            busyEvents: [past]
        )
        #expect(inspection.showsReturnToNow)
        #expect(!inspection.infoLine.isConflict)
        #expect(inspection.infoLine == .range(DateInterval(start: start, duration: 25 * 60)))
        #expect(inspection.overlapSlices == [DateInterval(start: past.startDate, end: past.endDate)])
    }

    @Test("A window straddling Now still includes the inspected time before Now")
    func inspectionSpanningNow() {
        let now = makeDate(hour: 13)
        let standup = makeEvent(title: "Standup", startHour: 12, startMinute: 40, endHour: 13)
        let start = makeDate(hour: 12, minute: 35)
        let inspection = DayTimelineEngine.ribbonInspection(
            inspectStart: start,
            durationSeconds: 30 * 60,
            now: now,
            busyEvents: [standup]
        )
        #expect(inspection.infoLine.text(calendar: Self.fixedCalendar) == "Meeting conflict · Standup")
        #expect(inspection.overlapSlices == [DateInterval(start: standup.startDate, end: standup.endDate)])
    }

    @Test("An empty info line at Now becomes a plain time range when inspecting a clear window")
    func clearInspectionInfo() {
        let now = makeDate(hour: 13, minute: 0)
        for offset in [-181.0, -180, 0, 180, 181] {
            let inspection = DayTimelineEngine.ribbonInspection(
                inspectStart: now.addingTimeInterval(offset),
                durationSeconds: 25 * 60,
                now: now,
                busyEvents: []
            )
            #expect(inspection.showsReturnToNow == (abs(offset) > 180))
            #expect(!inspection.infoLine.isConflict)
            let expected: RibbonInspection.InfoLine = abs(offset) > 180
                ? .range(DateInterval(start: now.addingTimeInterval(offset), duration: 25 * 60))
                : .hidden
            #expect(inspection.infoLine == expected)
            #expect(inspection.overlapSlices.isEmpty)
        }
    }

    @Test("Conflict info uses the largest individual overlap while the hatch covers every exact slice")
    func conflictInspectionInfo() {
        let now = makeDate(hour: 13)
        let events = [
            makeEvent(id: "short", title: "Standup", startHour: 12, startMinute: 50, endHour: 13, endMinute: 3),
            makeEvent(id: "long", title: "产品架构评审会", startHour: 13, startMinute: 16, endHour: 14),
            makeEvent(id: "touch", title: "Next", startHour: 13, startMinute: 25, endHour: 14)
        ]
        let inspection = DayTimelineEngine.ribbonInspection(
            inspectStart: now.addingTimeInterval(120),
            durationSeconds: 25 * 60,
            now: now,
            busyEvents: events
        )
        #expect(inspection.start == now)
        #expect(!inspection.showsReturnToNow)
        #expect(inspection.infoLine.isConflict)
        #expect(inspection.infoLine.text(calendar: Self.fixedCalendar) == "Meeting conflict · 产品架构评审会")
        #expect(inspection.infoLine.accessibilityValue(minutes: 25) == "25 minutes, meeting conflict at minute 16: 产品架构评审会")
        #expect(inspection.overlapSlices == [
            DateInterval(start: now, end: makeDate(hour: 13, minute: 3)),
            DateInterval(start: makeDate(hour: 13, minute: 16), end: makeDate(hour: 13, minute: 25))
        ])
    }
}

private struct StubCalendarProvider: CalendarSourceProvider {
    let calendars: [CalendarDescriptor]
    let events: [CalendarEvent]

    var authorizationState: CalendarAuthorizationState { .fullAccess }

    func requestAccess() async -> CalendarAuthorizationState { .fullAccess }

    func fetchCalendars() async -> [CalendarDescriptor] { calendars }

    func fetchEvents(in range: ClosedRange<Date>) async -> [CalendarEvent] {
        events.filter { $0.endDate > range.lowerBound && $0.startDate < range.upperBound }
    }
}
