import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("Today widget when every task is done")
struct TodayAllDoneTests {
    private let calendar = Self.calendar("UTC")
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_765_152_000)) // 2025-12-08 00:00 UTC

    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    private func hour(_ hour: Double) -> Date { Date(timeIntervalSince1970: 1_765_152_000 + hour * 3_600) }

    private func engine(_ endBehavior: FocusEndBehavior = .keepCounting) -> PomodoroEngine {
        PomodoroEngine(clock: clock, store: InMemoryFocusStore(), settings: FocusSettings(endBehavior: endBehavior))
    }

    private func stored(_ snapshot: TaskWidgetSnapshot) throws -> TaskWidgetSnapshot {
        try JSONDecoder().decode(TaskWidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
    }

    private func finishedDay(open: Bool = false) throws -> PomodoroEngine {
        clock.set(hour(0))
        let engine = engine()
        let done = try #require(engine.addTask(title: "Done", deadline: hour(12)))
        if open { engine.addTask(title: "Open", deadline: hour(20)) }
        engine.addTask(title: "Tomorrow", deadline: hour(30))
        engine.addTask(title: "Undated")
        engine.completeWidgetTask(done.id)
        return engine
    }

    @Test(arguments: [
        ("0:00", .night), ("4:59", .night), ("5:00", .morning), ("11:59", .morning), ("12:00", .afternoon),
        ("16:59", .afternoon), ("17:00", .evening), ("20:59", .evening), ("21:00", .night), ("23:59", .night)
    ] as [(String, TodayWidgetTasks.AllDone.DayPart)])
    func aFinishedDayFollowsTheClock(at time: String, dayPart: TodayWidgetTasks.AllDone.DayPart) throws {
        let parts = time.split(separator: ":").compactMap { Double($0) }
        let now = hour(parts[0]).addingTimeInterval(parts[1] * 60)
        let snapshot = try stored(finishedDay().taskWidgetSnapshot())
        let allDone = snapshot.todayTasks(at: now, calendar: calendar).allDone
        #expect(allDone == .init(dayPart: dayPart, invitesToRest: true))
    }

    @Test func theDayPartUsesTheTimeZoneOfTheWidget() throws {
        // Half past eleven at night in UTC is half past seven in the morning in Shanghai, still on a day with a finished task.
        clock.set(hour(23.4))
        let engine = engine()
        let done = try #require(engine.addTask(title: "Done", deadline: hour(23.45)))
        engine.completeWidgetTask(done.id)
        let snapshot = engine.taskWidgetSnapshot()
        #expect(snapshot.todayTasks(at: hour(23.5), calendar: calendar).allDone?.dayPart == .night)
        let shanghai = Self.calendar("Asia/Shanghai")
        #expect(snapshot.todayTasks(at: hour(23.5), calendar: shanghai).allDone?.dayPart == .morning)
    }

    @Test func onlyAFinishedDaySaysAllDone() throws {
        let open = try finishedDay(open: true).taskWidgetSnapshot().todayTasks(at: hour(10), calendar: calendar)
        #expect(open.open.map(\.title) == ["Open"])
        #expect(open.allDone == nil)

        let engine = engine()
        engine.addTask(title: "Tomorrow", deadline: hour(30))
        engine.addTask(title: "Undated")
        let empty = engine.taskWidgetSnapshot().todayTasks(at: hour(10), calendar: calendar)
        #expect(empty.total == 0)
        #expect(empty.allDone == nil)
    }

    /// The Today group has no place for a running task of another day, an undated one or a queue item.
    @Test(arguments: ["Tomorrow", "Undated"])
    func aRunningOrPausedTimerDoesNotInviteToRest(title: String) throws {
        let engine = try finishedDay()
        let other = try #require(engine.tasks.first { $0.title == title })
        clock.set(hour(18))
        engine.startWidgetTask(other.id)
        func allDone() throws -> TodayWidgetTasks.AllDone? {
            try stored(engine.taskWidgetSnapshot()).todayTasks(at: clock.now(), calendar: calendar).allDone
        }
        #expect(try allDone() == .init(dayPart: .evening, invitesToRest: false))
        clock.advance(by: 60)
        engine.pauseFocus()
        #expect(try allDone()?.invitesToRest == false)
        engine.stopFocusSession()
        #expect(try allDone()?.invitesToRest == true)
    }

    @Test func theInvitationComesBackWhenAnAutomaticBreakEndsTheTimer() throws {
        clock.set(hour(9))
        let engine = engine(.automaticBreak)
        let done = try #require(engine.addTask(title: "Done", deadline: hour(12)))
        let other = try #require(engine.addTask(title: "Undated"))
        engine.completeWidgetTask(done.id)
        engine.startWidgetTask(other.id)
        let snapshot = try stored(engine.taskWidgetSnapshot())
        let end = hour(9).addingTimeInterval(1_500)
        #expect(snapshot.todayTasks(at: end.addingTimeInterval(-1), calendar: calendar).allDone?.invitesToRest == false)
        #expect(snapshot.todayTasks(at: end, calendar: calendar).allDone?.invitesToRest == true)
        #expect(snapshot.todayRefreshDates(after: clock.now(), calendar: calendar).contains(end))
    }

    /// The picture of a finished day changes at these times, also on a day of 23, 24 or 25 hours.
    @Test(arguments: [(3, 9), (6, 1), (11, 2)])
    func theTimelineAlreadyHasAnEntryWhenThePictureChanges(month: Int, day: Int) throws {
        let losAngeles = Self.calendar("America/Los_Angeles")
        func time(_ hour: Int) throws -> Date {
            try #require(losAngeles.date(from: DateComponents(year: 2025, month: month, day: day, hour: hour)))
        }
        let dates = TaskWidgetSnapshot.empty.todayRefreshDates(after: try time(0), calendar: losAngeles)
        #expect(Set(dates).isSuperset(of: try [5, 12, 17, 21].map(time)))
    }
}
