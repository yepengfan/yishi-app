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
    }

    private static func registerBusyEventSetupSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("an empty calendar timeline workspace at reference time") { world, _ in
            world.calendarEvents = []
            world.aggregatedEvents = []
            world.lastLoupeEvaluation = nil
            world.lastIsExpanded = false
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
            "I evaluate the (collapsed|expanded) timeline window at Now for (\\d+) minutes"
        ) { world, captures in
            world.lastIsExpanded = captures[0] == "expanded"
            let duration = (Double(captures[1]) ?? 25) * 60
            let now = world.clock.now()
            let busy = world.engine.visibleBusyEvents(from: world.calendarEvents)
            world.lastLoupeEvaluation = DayTimelineEngine.evaluateWindow(
                start: now,
                durationSeconds: duration,
                now: now,
                busyEvents: busy,
                sessions: world.recordedSessions
            )
        }

        try registry.register(
            "I evaluate the (collapsed|expanded) timeline window at offset (-?\\d+) minutes for (\\d+) minutes"
        ) { world, captures in
            world.lastIsExpanded = captures[0] == "expanded"
            let offsetMinutes = Double(captures[1]) ?? 0
            let duration = (Double(captures[2]) ?? 25) * 60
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

        try registry.register("the timeline readout capsule should be (hidden|visible)") { world, captures in
            guard let evaluation = world.lastLoupeEvaluation else {
                throw GherkinStepError.assertionFailed("No loupe evaluation recorded")
            }
            let expectedVisible = captures[0] == "visible"
            let actualVisible = DayTimelineEngine.shouldShowReadout(
                isExpanded: world.lastIsExpanded,
                evaluation: evaluation
            )
            #expect(actualVisible == expectedVisible)
        }

        try registry.register(
            "releasing the ribbon at offset (-?\\d+) minutes should (auto-collapse|stay expanded)"
        ) { world, captures in
            let offsetMinutes = Double(captures[0]) ?? 0
            let expectedAutoCollapse = captures[1] == "auto-collapse"
            let now = world.clock.now()
            let inspectStart = now.addingTimeInterval(offsetMinutes * 60)
            let actual = DayTimelineEngine.shouldAutoCollapseOnRelease(inspectStart: inspectStart, now: now)
            #expect(actual == expectedAutoCollapse)
        }

        try registry.register("calendar \"([^\"]+)\" should remain hidden") { world, captures in
            #expect(world.engine.isCalendarHidden(captures[0]))
        }

        try registry.register("there should be (\\d+) unique calendar events") { world, captures in
            let expectedCount = Int(captures[0]) ?? -1
            #expect(world.aggregatedEvents.count == expectedCount)
        }
    }
}
