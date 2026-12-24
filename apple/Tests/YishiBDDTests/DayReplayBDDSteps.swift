import Foundation
import Testing
@testable import YishiCore

@MainActor
final class DayReplayBDDWorld {
    var calendar: Calendar
    var now = Date.distantPast
    var selection = ScheduleDaySelection()
    var sessions: [FocusSession] = []
    var events: [CalendarEvent] = []
    var hasCalendarAccess = true
    var sleep = SleepSchedule()
    var replay: DayReplay?
    var clock: DayReplayClock?
    var playbackNow = Date(timeIntervalSince1970: 0)

    init() {
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
    }

    /// A 2026 date such as "December 20", at a time such as "14:30".
    func date(_ day: String, _ time: String = "00:00") throws -> Date {
        let words = day.split(separator: " "), clock = time.split(separator: ":").compactMap { Int($0) }
        let month = try #require(["March": 3, "November": 11, "December": 12][String(words[0])])
        return try #require(calendar.date(from: DateComponents(
            year: 2026, month: month, day: Int(words[1]), hour: clock[0], minute: clock[1]
        )))
    }

    func span(at time: String) throws -> (replay: DayReplay, minute: Double) {
        let replay = try #require(replay), clock = time.split(separator: ":").compactMap { Double($0) }
        return (replay, clock[0] * 60 + clock[1])
    }
}

@MainActor
enum DayReplayBDDSteps {
    private static let day = "([A-Z][a-z]+ [0-9]+)"
    private static let time = "([0-9]{2}:[0-9]{2})"

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registerSelection(on: registry)
        try registerRecords(on: registry)
        try registerResults(on: registry)
        try registerPlayback(on: registry)
    }

    private static func registerSelection(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("it is 1 minute before midnight on \(day)") { world, captures in
            world.replay.now = try world.replay.date(captures[0], "23:59")
        }
        try registry.register("Schedule shows today") { world, _ in
            let replay = world.replay
            #expect(replay.selection.isToday(at: replay.now, calendar: replay.calendar))
        }
        try registry.register("Schedule moves (back|forward) ([0-9]+) days?") { world, captures in
            let count = try #require(Int(captures[1])), replay = world.replay
            replay.selection.step(captures[0] == "back" ? -count : count, now: replay.now, calendar: replay.calendar)
        }
        try registry.register("([0-9]+) minutes? pass(?:es)?") { world, captures in
            world.replay.now += try #require(Double(captures[0])) * 60
        }
        try registry.register("Schedule does not offer a replay") { world, _ in
            let replay = world.replay
            #expect(replay.selection.endedDay(at: replay.now, calendar: replay.calendar) == nil)
        }
        try registry.register("Schedule offers a replay of \(day)") { world, captures in
            let replay = world.replay
            let ended = replay.selection.endedDay(at: replay.now, calendar: replay.calendar)
            let expected = try replay.date(captures[0])
            #expect(ended?.start == expected)
        }
    }

    private static func registerRecords(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a focus session from \(time) on \(day) to \(time) on \(day)") { world, captures in
            let start = try world.replay.date(captures[1], captures[0])
            addSession(from: start, to: try world.replay.date(captures[3], captures[2]), in: world.replay)
        }
        try registry.register("a focus session from \(time) to \(time) on \(day)") { world, captures in
            let start = try world.replay.date(captures[2], captures[0])
            addSession(from: start, to: try world.replay.date(captures[2], captures[1]), in: world.replay)
        }
        try registry.register("a meeting from \(time) to \(time) on \(day)") { world, captures in
            world.replay.events.append(CalendarEvent(
                id: captures[0], title: "Review", startDate: try world.replay.date(captures[2], captures[0]),
                endDate: try world.replay.date(captures[2], captures[1]), isAllDay: false, availability: .busy,
                participationStatus: .accepted, calendarID: "work", calendarTitle: "Work", accountName: "Apple",
                sourceKind: .apple
            ))
        }
        try registry.register("calendar access is off") { world, _ in world.replay.hasCalendarAccess = false }
        try registry.register("the time zone is (.+)") { world, captures in
            world.replay.calendar.timeZone = try #require(TimeZone(identifier: captures[0]))
        }
        try registry.register("the usual sleep is from \(time) to \(time)") { world, captures in
            let minutes = captures.map { text in
                let parts = text.split(separator: ":").compactMap { Int($0) }
                return parts[0] * 60 + parts[1]
            }
            world.replay.sleep = SleepSchedule(bedtime: minutes[0], wakeTime: minutes[1])
        }
        try registry.register("I replay \(day)") { world, captures in
            let replay = world.replay, start = try replay.date(captures[0])
            let schedule = ScheduleDay(
                day: start, now: start.addingTimeInterval(3 * 86_400), calendar: replay.calendar,
                events: replay.hasCalendarAccess ? replay.events : [], sessions: replay.sessions, activeSession: nil
            )
            replay.replay = DayReplay(day: schedule, sleep: replay.sleep, calendar: replay.calendar)
        }
    }

    private static func registerResults(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("\(time) shows (?:a )?(focus|meeting|sleep|rest)") { world, captures in
            let kinds: [String: DayReplay.Kind] = ["focus": .focus, "meeting": .meeting, "sleep": .sleep, "rest": .rest]
            let (replay, minute) = try world.replay.span(at: captures[0])
            #expect(replay.kind(at: minute) == kinds[captures[1]], "\(captures[0])")
        }
        try registry.register("the person is at the desk at \(time)") { world, captures in
            let (replay, minute) = try world.replay.span(at: captures[0])
            #expect(replay.sceneKind(at: minute).isAtDesk)
            #expect(DayReplayJourney(replay).position(at: minute).station == 4)
        }
        try registry.register("the replay has ([0-9]+) minutes of focus and ([0-9]+) focus sessions?") { world, captures in
            let totals = try #require(world.replay.replay).totals
            #expect(totals.focusSeconds == (Double(captures[0]) ?? -1) * 60)
            #expect(totals.focusCount == Int(captures[1]))
            #expect(world.replay.replay?.finishedFocusTimes.count == Int(captures[1]))
        }
        try registry.register("the replay has ([0-9]+) minutes of meetings") { world, captures in
            let totals = try #require(world.replay.replay).totals
            #expect(totals.meetingSeconds == (Double(captures[0]) ?? -1) * 60)
        }
        try registry.register("the replay lasts ([0-9]+) hours and plays for ([0-9]+) seconds") { world, captures in
            let replay = try #require(world.replay.replay)
            #expect(replay.length == (Double(captures[0]) ?? -1) * 60)
            #expect(DayReplayClock(length: replay.length).remainingTime(at: .now) == Double(captures[1]))
        }
        try registry.register("([0-9]+) hours into the replay the clock reads ([0-9]+)") { world, captures in
            let replay = try #require(world.replay.replay)
            #expect(replay.hour(at: (Double(captures[0]) ?? -1) * 60) == Double(captures[1]))
        }
    }

    private static func registerPlayback(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the playhead is at \(time)") { world, captures in
            let (replay, minute) = try world.replay.span(at: captures[0])
            let clock = world.replay.clock ?? DayReplayClock(length: replay.length)
            clock.seek(to: minute, at: world.replay.playbackNow)
            world.replay.clock = clock
        }
        try registry.register("playback starts") { world, _ in
            try #require(world.replay.clock).play(at: world.replay.playbackNow)
        }
        let move = "([0-9]+) seconds? pass(?:es)? and the replay goes (back|forward) ([0-9]+) hours?"
        try registry.register(move) { world, captures in
            let clock = try #require(world.replay.clock), hours = try #require(Int(captures[2]))
            world.replay.playbackNow += try #require(Double(captures[0]))
            clock.step(hours: captures[1] == "back" ? -hours : hours, at: world.replay.playbackNow)
        }
        try registry.register("playback ends ([0-9]+) seconds? later") { world, captures in
            let clock = try #require(world.replay.clock)
            #expect(clock.endDate == world.replay.playbackNow + (try #require(Double(captures[0]))))
        }
        try registry.register("playback reaches the end") { world, _ in
            let clock = try #require(world.replay.clock)
            world.replay.playbackNow = try #require(clock.endDate)
            clock.settle(at: world.replay.playbackNow)
        }
        try registry.register("the replay is stopped on the summary") { world, _ in
            let clock = try #require(world.replay.clock)
            #expect(!clock.isPlaying)
            #expect(clock.isFinished(at: world.replay.playbackNow))
            #expect(clock.endDate == nil)
        }
        try registry.register("I play the day again") { world, _ in
            try #require(world.replay.clock).toggle(at: world.replay.playbackNow)
        }
    }

    private static func addSession(from start: Date, to end: Date, in replay: DayReplayBDDWorld) {
        let seconds = end.timeIntervalSince(start)
        replay.sessions.append(FocusSession(
            taskID: UUID(), taskTitle: "Draft", startedAt: start, endedAt: end, plannedSeconds: seconds,
            actualSeconds: seconds, outcome: .completed
        ))
    }
}
