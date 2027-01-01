import Foundation
import Testing
@testable import YishiCore

@MainActor
enum TodayWidgetBDDSteps {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registerStripSteps(on: registry)
        try registerTaskSteps(on: registry)
        try registerLeavingSteps(on: registry)
        try registerSecondTapSteps(on: registry)
        try registerAllDoneSteps(on: registry)
        try registerDaySteps(on: registry)
        try registerLockScreenSteps(on: registry)
    }

    private static func registerStripSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a day with a completed session, an early stop and an overtime session") { world, _ in
            world.engine.settings = FocusSettings(endBehavior: .keepCounting)
            let task = try #require(world.engine.addTask(title: "Review", deadline: world.clock.now().addingTimeInterval(86_400)))
            world.clock.set(date(world, hour: 8))
            for minutes in [25, 10, 35] {
                world.engine.startWidgetTask(task.id)
                world.clock.advance(by: Double(minutes * 60))
                world.engine.tick()
                world.engine.finishSession(outcome: minutes == 10 ? .interrupted : .completed)
                world.clock.advance(by: 300)
            }
        }
        try registry.register("the Today widget shows the same blocks and spent time as the Schedule page") { world, _ in
            let page = ScheduleDay(
                day: world.clock.now(), now: world.clock.now(), calendar: calendar, events: [],
                sessions: world.engine.sessions, activeSession: world.engine.activeSession
            )
            let widget = widgetDay(world)
            #expect(widget.spentSeconds == 70 * 60)
            #expect(widget.spentSeconds == page.spentSeconds)
            #expect(widget.focus.map(\.interval) == page.focus.map(\.interval))
            #expect(widget.focus.map(\.status) == [.completed, .stoppedEarly, .overrun])
        }
        try registry.register("the Today widget counts 2 completed focus sessions") { world, _ in
            #expect(widgetDay(world).completedPomodoros == 2)
        }
        try registry.register("the overtime block turns slate blue after its planned end") { world, _ in
            let strip = try strip(world)
            let block = try #require(strip.blocks.last)
            let overrunStart = try #require(block.overrunStart)
            #expect(abs((overrunStart - block.start) / (block.end - block.start) - 25.0 / 35) < 0.0001)
            #expect(strip.blocks.dropLast().allSatisfy { $0.overrunStart == nil })
        }
        try registry.register("a focus session at 4:40 today") { world, _ in
            let task = try #require(world.engine.addTask(title: "Early"))
            world.clock.set(date(world, hour: 4).addingTimeInterval(40 * 60))
            world.engine.startWidgetTask(task.id)
            world.clock.advance(by: 600)
            world.engine.stopFocusSession()
            world.clock.set(date(world, hour: 9))
        }
        try registry.register("the time strip runs from hour (\\d+) to 24") { world, captures in
            let ticks = try strip(world).ticks
            #expect(ticks.first?.hour == Int(captures[0]))
            #expect(ticks.first?.position == 0)
            #expect(ticks.last?.hour == 24)
            #expect(ticks.last?.position == 1)
        }
        try registry.register("the widget's day has no session before 6:00") { world, _ in
            world.clock.set(date(world, hour: 24 + 9))
        }
        try registry.register("ten minutes pass in the Today widget") { world, _ in
            world.clock.advance(by: 600)
        }
        try registry.register("the time strip outlines one ten-minute running block") { world, _ in
            let day = widgetDay(world)
            #expect(day.focus.map(\.interval.duration) == [600])
            let blocks = try strip(world).blocks
            #expect(blocks.map(\.isRunning) == [true])
        }
    }

    private static func registerTaskSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the Today widget marks that task in progress and offers no play button") { world, _ in
            let snapshot = world.engine.taskWidgetSnapshot()
            let tasks = snapshot.todayTasks(at: world.clock.now(), calendar: calendar)
            #expect(snapshot.focus(at: world.clock.now())?.taskID == tasks.open.first?.id)
            #expect(!snapshot.canStart(at: world.clock.now()))
        }
        try registry.register("three tasks due today in a manual order") { world, _ in
            // Distinct deadlines fix the automatic order, so the manual one always differs from it.
            let ids = ["First", "Second", "Third"].enumerated().compactMap { index, title in
                let deadline = world.clock.now().addingTimeInterval(3_600 + Double(index) * 600)
                return world.engine.addTask(title: title, deadline: deadline)?.id
            }
            #expect(world.engine.setTodayTaskOrder([ids[2], ids[0], ids[1]], calendar: calendar))
        }
        try registry.register("I complete the first Today task from the widget") { world, _ in
            let tasks = world.engine.taskWidgetSnapshot().todayTasks(at: world.clock.now(), calendar: calendar)
            world.engine.completeWidgetTask(try #require(tasks.open.first).id, calendar: calendar)
        }
        try registry.register("I complete the second Today task from the widget") { world, _ in
            let tasks = world.engine.taskWidgetSnapshot().todayTasks(at: world.clock.now(), calendar: calendar)
            world.engine.completeWidgetTask(try #require(tasks.open.dropFirst().first).id, calendar: calendar)
        }
        try registry.register("the Today widget lists only the other two in order") { world, _ in
            let tasks = world.engine.taskWidgetSnapshot().todayTasks(at: world.clock.now(), calendar: calendar)
            let page = world.engine.planningTaskGroups(
                for: world.engine.rankedPlan(), at: world.clock.now(), calendar: calendar
            )
            #expect(tasks.open.map(\.title) == ["First", "Second"])
            #expect(tasks.open.map(\.id) == page.today.map(\.id))
        }
        try registry.register("the Today widget shows 1 of 3 tasks done") { world, _ in
            let tasks = world.engine.taskWidgetSnapshot().todayTasks(at: world.clock.now(), calendar: calendar)
            #expect(tasks.doneCount == 1)
            #expect(tasks.total == 3)
        }
    }

    private static func registerLeavingSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register(
            "for 3 seconds the Today widget shows \"(\\w+)\" as finished above \"(\\w+)\" and \"(\\w+)\""
        ) { world, titles in
            for seconds in [0, 2.9] {
                let rows = widgetTasks(world, at: world.clock.now().addingTimeInterval(seconds)).rows
                #expect(rows.map(\.title) == titles)
                #expect(rows.map(\.isDone) == [true, false, false])
            }
        }
        try registry.register("after 3 seconds the Today widget shows \"(\\w+)\" and \"(\\w+)\"") { world, titles in
            let rows = widgetTasks(world, at: world.clock.now().addingTimeInterval(3)).rows
            #expect(rows.map(\.title) == titles)
            #expect(rows.allSatisfy { !$0.isDone })
        }
        try registry.register("I complete the next Today task from the widget 2 seconds later") { world, _ in
            world.clock.advance(by: 2)
            let open = widgetTasks(world, at: world.clock.now()).open
            world.engine.completeWidgetTask(try #require(open.first).id, calendar: calendar)
        }
        try registry.register(
            "for 3 seconds the Today widget shows \"(\\w+)\" and \"(\\w+)\" as finished above \"(\\w+)\""
        ) { world, titles in
            for seconds in [0, 2.9] {
                let rows = widgetTasks(world, at: world.clock.now().addingTimeInterval(seconds)).rows
                #expect(rows.map(\.title) == titles)
                #expect(rows.map(\.isDone) == [true, true, false])
            }
        }
        try registry.register("after 3 seconds the Today widget shows only \"(\\w+)\"") { world, titles in
            #expect(widgetTasks(world, at: world.clock.now().addingTimeInterval(3)).rows.map(\.title) == titles)
        }
        try registry.register("the Today widget is scheduled to refresh after 3 seconds") { world, _ in
            let now = world.clock.now()
            let dates = world.engine.taskWidgetSnapshot().todaySchedule(after: now, calendar: calendar).dates
            #expect(dates.first == now.addingTimeInterval(3))
        }
    }

    private static func registerSecondTapSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("I tap the finished task in the widget again") { world, _ in
            world.clock.advance(by: 2)
            let rows = world.engine.taskWidgetSnapshot()
                .nextTasks(at: world.clock.now(), calendar: calendar, includingDone: true)
            let finished = try #require(rows.first { $0.isDone })
            world.engine.undoWidgetCompletion(finished.id)
        }
        try registry.register(
            "the Today widget shows \"(\\w+)\", \"(\\w+)\" and \"(\\w+)\" with nothing finished"
        ) { world, titles in
            let tasks = widgetTasks(world, at: world.clock.now())
            #expect(tasks.rows.map(\.title) == titles)
            #expect(tasks.open.map(\.title) == titles)
            #expect(tasks.doneCount == 0)
        }
        for place in ["same place", "first task"] {
            try registry.register("I tap the \(place) right after the finished task has left") { world, _ in
                world.clock.advance(by: 3.4)
                let now = world.clock.now()
                let snapshot = world.engine.taskWidgetSnapshot()
                let first = try #require(widgetTasks(world, at: now).rows.first)
                let moves = snapshot.todayMoves(at: now, limit: 3, calendar: calendar)
                world.engine.completeWidgetTask(first.id, movedAt: moves[first.id])
            }
        }
        try registry.register("the Today widget shows \"(\\w+)\" as finished and \"(\\w+)\" as open") { world, titles in
            let rows = widgetTasks(world, at: world.clock.now()).rows
            #expect(rows.map(\.title) == titles)
            #expect(rows.map(\.isDone) == [true, false])
        }
        try registry.register("for 3 seconds the Today widget shows \"(\\w+)\" as finished") { world, titles in
            for seconds in [0, 2.9] {
                let tasks = widgetTasks(world, at: world.clock.now().addingTimeInterval(seconds))
                #expect(tasks.rows.map(\.title) == titles)
                #expect(tasks.rows.allSatisfy { $0.isDone })
                #expect(tasks.allDone == nil)
            }
        }
        try registry.register("the finished task has left the widget") { world, _ in world.clock.advance(by: 5) }
        try registry.register("after 3 seconds the Today widget says all done") { world, _ in
            let tasks = widgetTasks(world, at: world.clock.now().addingTimeInterval(3))
            #expect(tasks.rows.isEmpty)
            #expect(tasks.allDone != nil)
        }
    }

    private static func registerAllDoneSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the Today widget does not say all done") { world, _ in
            #expect(widgetTasks(world, at: world.clock.now()).allDone == nil)
        }
        try registry.register(
            "from (\\d+):(\\d+) to (\\d+):(\\d+) the Today widget says all done with the (\\w+) picture"
        ) { world, captures in
            let times = try captures.prefix(4).map { try #require(Double($0)) }
            let picture = try #require(TodayWidgetTasks.AllDone.DayPart(rawValue: captures[4]))
            for hour in [times[0] + times[1] / 60, times[2] + times[3] / 60] {
                let allDone = widgetTasks(world, at: date(world, hour: hour)).allDone
                #expect(allDone?.dayPart == picture, "\(hour)")
                #expect(allDone?.invitesToRest == true)
            }
        }
        try registry.register("the Today widget is scheduled to refresh when the picture changes") { world, _ in
            let start = date(world, hour: 0)
            let dates = world.engine.taskWidgetSnapshot().todayRefreshDates(after: start, calendar: calendar)
            #expect(Set(dates).isSuperset(of: [5, 12, 17, 21].map { date(world, hour: $0) }))
        }
        try registry.register("a task due tomorrow in the widget") { world, _ in
            world.engine.addTask(title: "Tomorrow", deadline: date(world, hour: 24 + 12))
        }
        try registry.register("I start the task due tomorrow from the widget") { world, _ in
            world.engine.startWidgetTask(try world.task(titled: "Tomorrow").id)
        }
        try registry.register("the Today widget says all done (with|without) an invitation to rest") { world, captures in
            let allDone = try #require(widgetTasks(world, at: world.clock.now()).allDone)
            #expect(allDone.invitesToRest == (captures[0] == "with"))
        }
        try registry.register("that timer stops") { world, _ in
            world.clock.advance(by: 600)
            world.engine.stopFocusSession()
        }
    }

    private static func registerDaySteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the Today widget is scheduled to refresh at midnight") { world, _ in
            let dates = world.engine.taskWidgetSnapshot().todayRefreshDates(after: world.clock.now(), calendar: calendar)
            #expect(dates.last == date(world, hour: 24))
        }
        try registry.register("after midnight it has no sessions and no finished tasks") { world, _ in
            let midnight = date(world, hour: 24)
            let snapshot = world.engine.taskWidgetSnapshot()
            #expect(snapshot.todayTasks(at: world.clock.now(), calendar: calendar).doneCount == 1)
            #expect(!snapshot.scheduleDay(at: world.clock.now(), calendar: calendar).focus.isEmpty)
            #expect(snapshot.scheduleDay(at: midnight, calendar: calendar).focus.isEmpty)
            #expect(snapshot.todayTasks(at: midnight, calendar: calendar).doneCount == 0)
        }
        try registry.register("a timer that starts 10 minutes before midnight and completes after 25 minutes") { world, _ in
            world.engine.settings = FocusSettings(endBehavior: .keepCounting)
            let task = try #require(world.engine.addTask(title: "Late"))
            world.clock.set(date(world, hour: 24).addingTimeInterval(-600))
            world.engine.startWidgetTask(task.id)
            world.clock.advance(by: 1_500)
            world.engine.tick()
            world.engine.stopFocusSession()
        }
        try registry.register(
            "the Today widget count(?:ed|s) (\\d+) focus sessions? and (\\d+) minutes on the day it (started|ended)"
        ) { world, captures in
            let day = captures[2] == "ended" ? world.clock.now() : date(world, hour: 0).addingTimeInterval(-1)
            let widget = world.engine.taskWidgetSnapshot().scheduleDay(at: day, calendar: calendar)
            #expect(widget.completedPomodoros == Int(captures[0]))
            #expect(Int(widget.spentSeconds / 60) == Int(captures[1]))
        }
        try registry.register("the Today widget has no sessions and no tasks") { world, _ in
            let day = widgetDay(world)
            #expect(day.focus.isEmpty)
            #expect(day.completedPomodoros == 0)
            let blocks = try strip(world).blocks
            #expect(blocks.isEmpty)
            #expect(world.engine.taskWidgetSnapshot().todayTasks(at: world.clock.now(), calendar: calendar).total == 0)
        }
    }

    private static func registerLockScreenSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("twelve focus sessions today with five-minute breaks") { world, _ in
            world.engine.settings = FocusSettings(endBehavior: .keepCounting)
            let task = try #require(world.engine.addTask(title: "Review"))
            world.clock.set(date(world, hour: 8))
            for _ in 0..<12 {
                world.engine.startWidgetTask(task.id)
                world.clock.advance(by: 1_500)
                world.engine.tick()
                world.engine.finishSession(outcome: .completed)
                world.clock.advance(by: 300)
            }
        }
        try registry.register("the Lock Screen ring shows (\\d+) separate bright segments") { world, captures in
            let segments = try ring(world).segments
            #expect(segments.count == Int(captures[0]))
            #expect(segments.allSatisfy { $0.length >= 1.4 && !$0.isRunning })
            #expect(zip(segments, segments.dropFirst()).allSatisfy { $1.start - $0.end >= 0.8 })
        }
        try registry.register("a thin mark on the Lock Screen ring shows the current time") { world, _ in
            let now = try #require(try ring(world).now)
            #expect(!now.endsRunningBlock)
        }
        try registry.register("the Lock Screen ring shows an open outline that ends at the current time") { world, _ in
            world.clock.advance(by: 60)
            let ring = try ring(world)
            let outline = try #require(ring.segments.last)
            #expect(outline.isRunning)
            #expect(outline.length == 4.5)
            #expect(ring.now?.endsRunningBlock == true)
        }
        try registry.register("a 25-minute timer with an automatic break started from the widget") { world, _ in
            world.engine.settings = FocusSettings(endBehavior: .automaticBreak)
            let task = try #require(world.engine.addTask(title: "Review"))
            world.clock.set(date(world, hour: 9))
            world.engine.startWidgetTask(task.id)
        }
        try registry.register("the Today widget is scheduled to refresh when that session ends") { world, _ in
            let dates = world.engine.taskWidgetSnapshot().todayRefreshDates(after: world.clock.now(), calendar: calendar)
            #expect(dates.contains(world.clock.now().addingTimeInterval(1_500)))
        }
        try registry.register("at that refresh it counts 1 focus session with nothing in progress") { world, _ in
            let end = world.clock.now().addingTimeInterval(1_500)
            let snapshot = world.engine.taskWidgetSnapshot()
            let day = snapshot.scheduleDay(at: end, calendar: calendar)
            #expect(day.completedPomodoros == 1)
            #expect(day.spentSeconds == 1_500)
            #expect(snapshot.focus(at: end) == nil)
            let blocks = try #require(FocusDayStrip(day: day, now: end, calendar: calendar)).blocks
            #expect(blocks.map(\.isRunning) == [false])
        }
    }

    /// The 270-degree ring of the smallest Lock Screen circle is about 113 points long.
    private static func ring(_ world: YishiBDDWorld) throws -> FocusDayStrip.Drawing {
        try strip(world).drawing(length: 113)
    }

    private static func date(_ world: YishiBDDWorld, hour: Double) -> Date {
        calendar.startOfDay(for: world.clock.now()).addingTimeInterval(hour * 3_600)
    }

    private static func widgetTasks(_ world: YishiBDDWorld, at date: Date) -> TodayWidgetTasks {
        world.engine.taskWidgetSnapshot().todayTasks(at: date, calendar: calendar)
    }

    private static func widgetDay(_ world: YishiBDDWorld) -> ScheduleDay {
        world.engine.taskWidgetSnapshot().scheduleDay(at: world.clock.now(), calendar: calendar)
    }

    private static func strip(_ world: YishiBDDWorld) throws -> FocusDayStrip {
        try #require(FocusDayStrip(day: widgetDay(world), now: world.clock.now(), calendar: calendar))
    }
}
