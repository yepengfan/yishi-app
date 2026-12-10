import Foundation
import Testing
@testable import YishiCore

@MainActor
enum CalendarTimelineBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registerBusyEventSetupSteps(on: registry)
        try registerSpecialEventSetupSteps(on: registry)
        try registerActionSteps(on: registry)
        try registerAssertionSteps(on: registry)
        try registerDialAssertionSteps(on: registry)
        try registerRecurringEventSteps(on: registry)
        try registerReturnButtonSteps(on: registry)
    }

    private static func registerBusyEventSetupSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("an empty calendar timeline workspace at reference time") { world, _ in
            world.calendarEvents = []
            world.aggregatedEvents = []
            world.lastLoupeEvaluation = nil
            world.lastInspection = nil
            world.returnButtonVisible = false
            world.lastDialSnap = nil
            world.lastDialSnapshot = nil
        }

        try registry.register(
            "a busy (Google|Apple) calendar event \"([^\"]+)\" starting in (\\d+) minutes for (\\d+) minutes"
        ) { world, captures in
            appendBusyEvent(
                to: world,
                sourceName: captures[0],
                title: captures[1],
                offsetMinutes: Double(captures[2]) ?? 0,
                durationMinutes: Double(captures[3]) ?? 0
            )
        }

        try registry.register(
            "a busy (Google|Apple) calendar event \"([^\"]+)\" starting (\\d+) minutes ago for (\\d+) minutes"
        ) { world, captures in
            appendBusyEvent(
                to: world,
                sourceName: captures[0],
                title: captures[1],
                offsetMinutes: -(Double(captures[2]) ?? 0),
                durationMinutes: Double(captures[3]) ?? 0
            )
        }

        try registry.register(
            "a busy calendar event \"([^\"]+)\" in calendar \"([^\"]+)\" starting in (\\d+) minutes for (\\d+) minutes"
        ) { world, captures in
            let start = world.clock.now().addingTimeInterval((Double(captures[2]) ?? 0) * 60)
            let end = start.addingTimeInterval((Double(captures[3]) ?? 0) * 60)
            world.calendarEvents.append(
                CalendarEvent(
                    id: "evt-\(world.calendarEvents.count)",
                    title: captures[0],
                    startDate: start,
                    endDate: end,
                    calendarID: captures[1],
                    calendarTitle: captures[1],
                    accountName: "iCloud",
                    sourceKind: .apple
                )
            )
        }

        try registry.register(
            "a completed Pomodoro session \"([^\"]+)\" starting (\\d+) minutes ago for (\\d+) minutes"
        ) { world, captures in
            let agoMinutes = Double(captures[1]) ?? 0
            let duration = Double(captures[2]) ?? 0
            let start = world.clock.now().addingTimeInterval(-agoMinutes * 60)
            let end = start.addingTimeInterval(duration * 60)
            world.recordedSessions.append(
                FocusSession(
                    taskID: UUID(),
                    taskTitle: captures[0],
                    startedAt: start,
                    endedAt: end,
                    plannedSeconds: duration * 60,
                    actualSeconds: duration * 60,
                    outcome: .completed
                )
            )
        }
    }

    private static func registerSpecialEventSetupSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("an all-day calendar event \"([^\"]+)\"") { world, captures in
            let start = world.clock.now().addingTimeInterval(-3600)
            world.calendarEvents.append(
                CalendarEvent(
                    id: "evt-\(world.calendarEvents.count)",
                    title: captures[0],
                    startDate: start,
                    endDate: start.addingTimeInterval(24 * 3600),
                    isAllDay: true,
                    calendarID: "cal-holidays",
                    calendarTitle: "Holidays",
                    accountName: "iCloud",
                    sourceKind: .apple
                )
            )
        }

        try registry.register(
            "a (free|declined) calendar event \"([^\"]+)\" starting in (\\d+) minutes for (\\d+) minutes"
        ) { world, captures in
            let isFree = captures[0] == "free"
            let start = world.clock.now().addingTimeInterval((Double(captures[2]) ?? 0) * 60)
            let end = start.addingTimeInterval((Double(captures[3]) ?? 0) * 60)
            world.calendarEvents.append(
                CalendarEvent(
                    id: "evt-\(world.calendarEvents.count)",
                    title: captures[1],
                    startDate: start,
                    endDate: end,
                    availability: isFree ? .free : .busy,
                    participationStatus: isFree ? .accepted : .declined,
                    calendarID: "cal-google",
                    calendarTitle: "Work",
                    accountName: "Google",
                    sourceKind: .google
                )
            )
        }

        let uidPattern = "a synced calendar event \"([^\"]+)\" with external UID \"([^\"]+)\" " +
            "starting in (\\d+) minutes for (\\d+) minutes in account \"([^\"]+)\""
        try registry.register(uidPattern) { world, captures in
            let offset = Double(captures[2]) ?? 0
            let duration = Double(captures[3]) ?? 0
            appendSyncedEvent(
                to: world,
                title: captures[0],
                externalUID: captures[1],
                minuteRange: offset...(offset + duration),
                account: captures[4]
            )
        }

        let noUIDPattern = "a synced calendar event \"([^\"]+)\" without external UID " +
            "starting in (\\d+) minutes for (\\d+) minutes in account \"([^\"]+)\""
        try registry.register(noUIDPattern) { world, captures in
            let offset = Double(captures[1]) ?? 0
            let duration = Double(captures[2]) ?? 0
            appendSyncedEvent(
                to: world,
                title: captures[0],
                externalUID: nil,
                minuteRange: offset...(offset + duration),
                account: captures[3]
            )
        }
    }

    private static func appendBusyEvent(
        to world: YishiBDDWorld,
        sourceName: String,
        title: String,
        offsetMinutes: Double,
        durationMinutes: Double
    ) {
        let sourceKind: CalendarSourceKind = sourceName == "Google" ? .google : .apple
        let start = world.clock.now().addingTimeInterval(offsetMinutes * 60)
        let end = start.addingTimeInterval(durationMinutes * 60)
        world.calendarEvents.append(
            CalendarEvent(
                id: "evt-\(world.calendarEvents.count)",
                title: title,
                startDate: start,
                endDate: end,
                calendarID: sourceKind == .google ? "cal-google" : "cal-apple",
                calendarTitle: sourceName,
                accountName: sourceName,
                sourceKind: sourceKind
            )
        )
    }

    private static func appendSyncedEvent(
        to world: YishiBDDWorld,
        title: String,
        externalUID: String?,
        minuteRange: ClosedRange<Double>,
        account: String
    ) {
        let start = world.clock.now().addingTimeInterval(minuteRange.lowerBound * 60)
        let end = world.clock.now().addingTimeInterval(minuteRange.upperBound * 60)
        let sourceKind: CalendarSourceKind = account == "Google" ? .google : .apple
        world.calendarEvents.append(
            CalendarEvent(
                id: "evt-\(world.calendarEvents.count)",
                externalUID: externalUID,
                title: title,
                startDate: start,
                endDate: end,
                calendarID: "cal-\(account.lowercased())",
                calendarTitle: account,
                accountName: account,
                sourceKind: sourceKind
            )
        )
    }

    private static func registerActionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(
            "I evaluate the timeline window at Now for (\\d+) minutes"
        ) { world, captures in
            let duration = (Double(captures[0]) ?? 25) * 60
            let now = world.clock.now()
            let busy = world.engine.visibleBusyEvents(from: world.calendarEvents)
            world.lastLoupeEvaluation = DayTimelineEngine.evaluateWindow(
                start: now,
                durationSeconds: duration,
                now: now,
                busyEvents: busy,
                sessions: world.recordedSessions
            )
            world.lastInspection = DayTimelineEngine.ribbonInspection(
                inspectStart: now,
                durationSeconds: duration,
                now: now,
                busyEvents: busy
            )
        }

        try registry.register(
            "I scroll the timeline to offset (-?\\d+) minutes for (\\d+) minutes"
        ) { world, captures in
            let offsetMinutes = Double(captures[0]) ?? 0
            let duration = (Double(captures[1]) ?? 25) * 60
            let now = world.clock.now()
            let inspectStart = now.addingTimeInterval(offsetMinutes * 60)
            let busy = world.engine.visibleBusyEvents(from: world.calendarEvents)
            world.lastLoupeEvaluation = DayTimelineEngine.evaluateWindow(
                start: inspectStart,
                durationSeconds: duration,
                now: now,
                busyEvents: busy,
                sessions: world.recordedSessions
            )
            world.lastInspection = DayTimelineEngine.ribbonInspection(
                inspectStart: inspectStart,
                durationSeconds: duration,
                now: now,
                busyEvents: busy
            )
        }

        try registry.register("I drag the focus dial to (\\d+) minutes") { world, captures in
            let rawMinutes = Double(captures[0]) ?? 25
            let now = world.clock.now()
            let busy = world.engine.visibleBusyEvents(from: world.calendarEvents)
            let preview = DayTimelineEngine.dialMeetingSnapshot(
                now: now,
                selectedDurationSeconds: rawMinutes * 60,
                busyEvents: busy
            )
            let snap = DayTimelineEngine.snappedDialMinutes(
                rawMinutes: rawMinutes,
                boundaryMinute: preview.nearestBoundaryMinute
            )
            world.lastDialSnap = snap
            world.engine.selectDuration(minutes: snap.minutes)
            world.lastDialSnapshot = DayTimelineEngine.dialMeetingSnapshot(
                now: now,
                selectedDurationSeconds: TimeInterval(snap.minutes * 60),
                busyEvents: busy
            )
        }

        try registry.register("I hide calendar \"([^\"]+)\" and reload from store") { world, captures in
            world.engine.setCalendarHidden(captures[0], hidden: true)
            world.reloadEngineFromStore()
        }

        try registry.register("I aggregate calendar events across providers") { world, _ in
            world.aggregatedEvents = CompositeCalendarAggregator.mergeEvents(world.calendarEvents)
        }
    }

    private static func registerAssertionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the loupe window should be free with (\\d+) minutes buffer") { world, captures in
            let expectedBuffer = Int(captures[0]) ?? -1
            guard case .free(let buffer, _) = world.lastLoupeEvaluation else {
                throw GherkinStepError.assertionFailed("Expected .free, got \(String(describing: world.lastLoupeEvaluation))")
            }
            #expect(buffer == expectedBuffer)
        }

        try registry.register("the loupe window should be free with no upcoming meeting") { world, _ in
            guard case .free(let buffer, let nextEventStart) = world.lastLoupeEvaluation else {
                throw GherkinStepError.assertionFailed("Expected .free, got \(String(describing: world.lastLoupeEvaluation))")
            }
            #expect(buffer == nil)
            #expect(nextEventStart == nil)
        }

        try registry.register(
            "the loupe window should conflict with \"([^\"]+)\" by (\\d+) minutes"
        ) { world, captures in
            let expectedTitle = captures[0]
            let expectedMinutes = Int(captures[1]) ?? -1
            guard case .conflict(let title, _, let overlapMinutes) = world.lastLoupeEvaluation else {
                throw GherkinStepError.assertionFailed("Expected .conflict, got \(String(describing: world.lastLoupeEvaluation))")
            }
            #expect(title == expectedTitle)
            #expect(overlapMinutes == expectedMinutes)
        }

        try registry.register("the loupe window should match past session \"([^\"]+)\"") { world, captures in
            guard case .past(let session, _) = world.lastLoupeEvaluation else {
                throw GherkinStepError.assertionFailed("Expected .past, got \(String(describing: world.lastLoupeEvaluation))")
            }
            #expect(session?.taskTitle == captures[0])
        }

        try registry.register("the return to Now button should be (hidden|visible)") { world, captures in
            #expect(world.lastInspection?.showsReturnToNow == (captures[0] == "visible"))
        }

        try registry.register("the dial info line should be empty") { world, _ in
            #expect(world.lastInspection?.infoLine == .hidden)
        }

        try registry.register("the dial info line should say \"([^\"]+)\"") { world, captures in
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
            #expect(world.lastInspection?.infoLine.text(calendar: calendar) == captures[0])
        }

        try registry.register("the ghost block should have (\\d+) conflict overlap slices") { world, captures in
            let expected = Int(captures[0]) ?? -1
            #expect(world.lastInspection?.overlapSlices.count == expected)
        }

        try registry.register(
            "the ghost block should have (\\d+) conflict overlap slice totaling (\\d+) minutes"
        ) { world, captures in
            let expectedCount = Int(captures[0]) ?? -1
            let expectedMinutes = Int(captures[1]) ?? -1
            #expect(world.lastInspection?.overlapSlices.count == expectedCount)
            let totalDuration = (world.lastInspection?.overlapSlices ?? []).reduce(0.0) { $0 + $1.duration }
            let totalMinutes = Int((totalDuration / 60).rounded())
            #expect(totalMinutes == expectedMinutes)
        }

        try registry.register("offset (-?\\d+) minutes should (be|not be) anchored near Now") { world, captures in
            let offsetMinutes = Double(captures[0]) ?? 0
            let expectedNear = captures[1] == "be"
            let now = world.clock.now()
            let inspectStart = now.addingTimeInterval(offsetMinutes * 60)
            #expect(DayTimelineEngine.isAnchoredNearNow(inspectStart: inspectStart, now: now) == expectedNear)
        }

        try registry.register("calendar \"([^\"]+)\" should remain hidden") { world, captures in
            #expect(world.engine.isCalendarHidden(captures[0]))
        }

        try registry.register("there should be (\\d+) unique calendar events") { world, captures in
            let expectedCount = Int(captures[0]) ?? -1
            #expect(world.aggregatedEvents.count == expectedCount)
        }
    }

    private static func registerDialAssertionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the dial should snap to (\\d+) minutes at the meeting boundary") { world, captures in
            let expected = Int(captures[0]) ?? -1
            #expect(world.lastDialSnap?.minutes == expected)
            #expect(world.lastDialSnap?.snappedToBoundary == true)
            #expect(world.engine.selectedDurationMinutes == expected)
        }

        try registry.register("the dial should settle at (\\d+) minutes without boundary snap") { world, captures in
            let expected = Int(captures[0]) ?? -1
            #expect(world.lastDialSnap?.minutes == expected)
            #expect(world.lastDialSnap?.snappedToBoundary == false)
            #expect(world.engine.selectedDurationMinutes == expected)
        }

        try registry.register(
            "the dial meeting snapshot for (\\d+) minutes should have (\\d+) meeting arc from (\\d+) to (\\d+) minutes"
        ) { world, captures in
            let duration = Double(captures[0]) ?? 25
            let expectedCount = Int(captures[1]) ?? -1
            let expectedStart = Double(captures[2]) ?? -1
            let expectedEnd = Double(captures[3]) ?? -1
            let busy = world.engine.visibleBusyEvents(from: world.calendarEvents)
            let snapshot = DayTimelineEngine.dialMeetingSnapshot(
                now: world.clock.now(),
                selectedDurationSeconds: duration * 60,
                busyEvents: busy
            )
            world.lastDialSnapshot = snapshot
            #expect(snapshot.meetingArcs.count == expectedCount)
            #expect(abs((snapshot.meetingArcs.first?.startMinute ?? -1) - expectedStart) < 0.01)
            #expect(abs((snapshot.meetingArcs.first?.endMinute ?? -1) - expectedEnd) < 0.01)
        }

        try registry.register(
            "the dial meeting snapshot should be aligned to the meeting boundary with no collision"
        ) { world, _ in
            guard let snapshot = world.lastDialSnapshot else {
                throw GherkinStepError.assertionFailed("No dial snapshot recorded")
            }
            #expect(snapshot.isAlignedToBoundary)
            #expect(!snapshot.isColliding)
            #expect(snapshot.overlapMinutes == 0)
        }

        let collidePattern = "the dial meeting snapshot for (\\d+) minutes should collide with \"([^\"]+)\" " +
            "from (\\d+) to (\\d+) minutes by (\\d+) minutes"
        try registry.register(collidePattern) { world, captures in
            let duration = Double(captures[0]) ?? 45
            let title = captures[1]
            let expectedOverlapStart = Double(captures[2]) ?? -1
            let expectedOverlapEnd = Double(captures[3]) ?? -1
            let expectedOverlapMinutes = Int(captures[4]) ?? -1
            let busy = world.engine.visibleBusyEvents(from: world.calendarEvents)
            let snapshot = DayTimelineEngine.dialMeetingSnapshot(
                now: world.clock.now(),
                selectedDurationSeconds: duration * 60,
                busyEvents: busy
            )
            #expect(snapshot.isColliding)
            #expect(snapshot.collidingMeetingTitle == title)
            #expect(snapshot.overlapMinutes == expectedOverlapMinutes)
            #expect(abs((snapshot.meetingArcs.first?.overlapStartMinute ?? -1) - expectedOverlapStart) < 0.01)
            #expect(abs((snapshot.meetingArcs.first?.overlapEndMinute ?? -1) - expectedOverlapEnd) < 0.01)
        }
    }
}

extension CalendarTimelineBDDSteps {
    private static func registerReturnButtonSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the ribbon is (moving|settled)") { world, captures in
            guard let inspection = world.lastInspection else {
                throw GherkinStepError.assertionFailed("No ribbon inspection recorded")
            }
            world.returnButtonVisible = DayTimelineEngine.returnButtonVisibility(
                wasVisible: world.returnButtonVisible,
                isAway: inspection.showsReturnToNow,
                isSettled: captures[0] == "settled"
            )
        }

        try registry.register("the ribbon control should remain (hidden|visible)") { world, captures in
            #expect(world.returnButtonVisible == (captures[0] == "visible"))
        }
    }
}

extension CalendarTimelineBDDSteps {
    private static func registerRecurringEventSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(
            "a daily Apple calendar event \"([^\"]+)\" starting in (\\d+) minutes for (\\d+) minutes"
        ) { world, captures in
            let offsetMinutes = Double(captures[1]) ?? 0
            let durationMinutes = Double(captures[2]) ?? 0
            for offset in [offsetMinutes - 24 * 60, offsetMinutes] {
                let start = world.clock.now().addingTimeInterval(offset * 60)
                world.calendarEvents.append(CalendarEvent(
                    id: "daily-calendar-series",
                    externalUID: "daily-calendar-event",
                    title: captures[0],
                    startDate: start,
                    endDate: start.addingTimeInterval(durationMinutes * 60),
                    calendarID: "cal-apple",
                    calendarTitle: "Personal",
                    accountName: "iCloud",
                    sourceKind: .apple
                ))
            }
        }

        try registry.register("the ribbon can distinguish both occurrences of the recurring event") { world, _ in
            let events = CompositeCalendarAggregator.mergeEvents(world.calendarEvents)
            let busyEvents = world.engine.visibleBusyEvents(from: events)
            #expect(Set(busyEvents.map(\.occurrenceID)).count == 2)
        }
    }
}
