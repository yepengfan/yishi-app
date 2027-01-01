import Foundation
import Testing
@testable import YishiCore
@testable import YishiUI

struct DayReplayTextTests {
    private let task = UUID()

    private func text(
        _ sessions: [(minutes: ClosedRange<Double>, planned: Double)], meeting: ClosedRange<Double>? = nil
    ) throws -> DayReplayText {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 20)))
        let records = sessions.map { minutes, planned in
            FocusSession(
                taskID: task, taskTitle: "Draft", startedAt: day.addingTimeInterval(minutes.lowerBound * 60),
                endedAt: day.addingTimeInterval(minutes.upperBound * 60), plannedSeconds: planned * 60,
                actualSeconds: (minutes.upperBound - minutes.lowerBound) * 60, outcome: .completed
            )
        }
        let events = meeting.map { minutes in
            CalendarEvent(
                id: "review", title: "Review", startDate: day.addingTimeInterval(minutes.lowerBound * 60),
                endDate: day.addingTimeInterval(minutes.upperBound * 60), isAllDay: false, availability: .busy,
                calendarID: "work", calendarTitle: "Work", accountName: "Apple", sourceKind: .apple
            )
        }
        let schedule = ScheduleDay(
            day: day, now: day.addingTimeInterval(200_000), calendar: calendar, events: events.map { [$0] } ?? [],
            sessions: records, activeSession: nil
        )
        return DayReplayText(replay: try #require(DayReplay(day: schedule, sleep: SleepSchedule(), calendar: calendar)))
    }

    @Test func eachKindHasItsOwnWords() throws {
        let text = try text([(600...640, 25)], meeting: 840...900)
        #expect(text.title(at: 610) == "Draft")
        #expect(text.detail(at: 610).hasPrefix("Focus · "))
        #expect(text.detail(at: 630).hasPrefix("Overrun · "))
        #expect(text.title(at: 850) == "Review")
        #expect(text.detail(at: 850).hasPrefix("Meeting · "))
        #expect(text.title(at: 60) == "Asleep")
        #expect(text.title(at: 700) == "Resting")
        #expect(text.detail(at: 700).isEmpty)
    }

    @Test func theDayEndsOnItsSummary() throws {
        let one = try text([(600...625, 25)])
        #expect(one.detail(at: 1440).hasPrefix("1 focus session · Sleep"))
        let two = try text([(600...625, 25), (630...655, 25)], meeting: 840...900)
        #expect(two.title(at: 1440).hasPrefix("Focused for "))
        #expect(two.detail(at: 1440).hasPrefix("2 focus sessions · Meetings "))
        #expect(two.scene(at: 1440).contains("2 focus sessions"))
    }

    /// English in Australia writes "35 min.", with a full stop of its own.
    @Test(arguments: [("en_AU", "Focused for 35 min. 1 focus"), ("en_US", "Focused for 35 min. 1 focus")])
    func theSpokenSummaryHasOneFullStop(locale: String, start: String) throws {
        var text = try text([(600...635, 35)])
        text.locale = Locale(identifier: locale)
        #expect(text.scene(at: 1440).hasPrefix(start), "\(text.scene(at: 1440))")
    }

    @Test func theSpokenSceneNamesTheTimeAndTheTask() throws {
        let text = try text([(600...640, 25)], meeting: 840...900)
        #expect(text.scene(at: 610) == "\(text.clock(at: 610)), focusing at the desk: Draft")
        #expect(text.scene(at: 630) == "\(text.clock(at: 630)), still focusing at the desk after the planned time: Draft")
        #expect(text.scene(at: 850) == "\(text.clock(at: 850)), in a meeting at the desk: Review")
        #expect(text.scene(at: 60) == "\(text.clock(at: 60)), asleep in bed")
        #expect(text.scene(at: 700) == "\(text.clock(at: 700)), resting")
    }
}
