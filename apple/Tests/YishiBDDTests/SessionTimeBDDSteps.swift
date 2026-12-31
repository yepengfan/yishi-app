import Foundation
import Testing
@testable import YishiCore

@MainActor
enum SessionTimeBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a 50-minute timer on \"([^\"]+)\" that keeps counting") { world, captures in
            world.engine.settings = FocusSettings(focusMinutes: 50, endBehavior: .keepCounting)
            let task = try #require(world.engine.addTask(title: captures[0]))
            #expect(world.engine.startTimer(for: .task(task.id)) == .opened)
        }
        try registry.register("it has run for (\\d+) minutes") { world, captures in
            try run(world, minutes: captures[0])
            world.longOverrun = world.engine.longOverrun()
        }
        try registry.register("it is paused for (\\d+) minutes and runs for (\\d+) more") { world, captures in
            world.engine.pauseFocus()
            try run(world, minutes: captures[0])
            world.engine.resumeFocus()
            try run(world, minutes: captures[1])
            world.longOverrun = world.engine.longOverrun()
        }
        try registry.register("no question about the recorded time is needed") { world, _ in
            #expect(world.longOverrun == nil)
        }
        try registry.register("the question offers (\\d+) minutes or (\\d+) minutes") { world, captures in
            let session = try #require(world.longOverrun?.session)
            #expect([session.plannedMinutes, session.roundedActualMinutes].map(String.init) == captures)
        }
        try registerAnswers(on: registry)
        try registerCorrections(on: registry)
    }

    private static func run(_ world: YishiBDDWorld, minutes: String) throws {
        world.clock.advance(by: try #require(Double(minutes)) * 60)
        world.engine.tick()
    }

    private static func registerAnswers(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I record only the planned time and take a break") { world, _ in
            world.engine.record(try #require(world.longOverrun), ending: .planned) { world.engine.logAndStartBreak() }
        }
        try registry.register("I record all of the time and stop") { world, _ in
            world.engine.record(try #require(world.longOverrun), ending: .recorded) { world.engine.stopFocusSession() }
        }
        try registry.register("I record until (\\d+) minutes after the start and stop") { world, captures in
            let overrun = try #require(world.longOverrun)
            let end = overrun.session.startedAt.addingTimeInterval(try #require(Double(captures[0])) * 60)
            world.engine.record(overrun, ending: .at(end)) { world.engine.stopFocusSession() }
        }
        try registry.register("I cancel the question") { world, _ in
            #expect(world.longOverrun != nil)
            world.longOverrun = nil
        }
        try registry.register("the timer still runs with (\\d+) minutes and nothing is recorded") { world, captures in
            #expect(world.engine.phase == .overrun)
            #expect(world.engine.elapsedFocusSeconds() / 60 == Double(captures[0]))
            #expect(world.engine.sessions.isEmpty)
        }
        let recorded = "\"([^\"]+)\" has one (completed )?session of (\\d+) minutes( that stopped early)?"
        try registry.register(recorded) { world, captures in
            let session = try #require(world.engine.sessions.first)
            #expect(world.engine.sessions.count == 1)
            #expect(session.taskTitle == captures[0])
            #expect(session.actualSeconds / 60 == Double(captures[2]))
            #expect(session.outcome == (captures[3].isEmpty ? .completed : .interrupted))
        }
        try registry.register("the break starts now") { world, _ in
            #expect(world.engine.phase == .breakTime)
            #expect(world.engine.breakContext?.startedAt == world.clock.now())
        }
    }

    private static func registerCorrections(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a recorded session of (\\d+) minutes with a plan of (\\d+) minutes") { world, captures in
            world.engine.settings = FocusSettings(focusMinutes: try #require(Int(captures[1])), endBehavior: .keepCounting)
            let task = try #require(world.engine.addTask(title: "Report"))
            world.engine.startTimer(for: .task(task.id))
            try run(world, minutes: captures[0])
            world.engine.stopFocusSession()
        }
        try registry.register("the next session starts (\\d+) minutes after it") { world, captures in
            try run(world, minutes: captures[0])
            let task = try #require(world.engine.addTask(title: "Next"))
            world.engine.startTimer(for: .task(task.id))
            try run(world, minutes: "5")
        }
        try registry.register("its end can be set from (\\d+) to (\\d+) minutes after its start") { world, captures in
            let session = try #require(world.engine.sessions.first)
            let range = try #require(world.engine.sessionEndRange(session.id))
            let limits = [range.lowerBound, range.upperBound].map { $0.timeIntervalSince(session.startedAt) / 60 }
            #expect(limits == captures.compactMap(Double.init))
        }
        try registry.register("I set the session to its planned time") { world, _ in
            world.engine.changeSessionEnd(try #require(world.engine.sessions.first).id, to: .planned)
        }
        try registry.register("I undo the change of the session") { world, _ in world.engine.undoSessionChange() }
        try registry.register("I delete the session and undo it after (\\d+) seconds") { world, captures in
            world.engine.deleteSession(try #require(world.engine.sessions.first).id)
            world.clock.advance(by: try #require(Double(captures[0])))
            world.engine.tick()
            world.engine.undoDeletion()
        }
        try registry.register("the day shows (\\d+) minutes of focus and one completed dot") { world, captures in
            let day = day(world)
            #expect(day.spentSeconds / 60 == Double(captures[0]))
            #expect(day.tasks.flatMap(\.pips).map(\.kind) == [.completed])
        }
        try registry.register("the day shows no recorded session") { world, _ in #expect(day(world).focus.isEmpty) }
    }

    private static func day(_ world: YishiBDDWorld) -> ScheduleDay {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return ScheduleDay(
            day: world.clock.now(), now: world.clock.now(), calendar: calendar, events: [],
            sessions: world.engine.sessions, activeSession: world.engine.activeSession
        )
    }
}
