#if DEBUG
import Foundation
import YishiCore

/// Snapshots for the Today widget captures. Each one is built by driving a real engine through the day.
@MainActor
struct TodayWidgetFixture {
    enum State: String, CaseIterable {
        case normal, running, overtime, stepsAndMore, longTitles, early, notStarted, empty, firstSession, twelveSessions
    }

    struct Titles: Codable {
        let regular: [String]
        let long: [String]

        static let english = Self(
            regular: ["Skill", "Training", "Quarterly review", "Algorithm", "Tidy the desk", "Call the dentist"],
            long: [
                "Prepare the quarterly platform reliability review for the leadership team",
                "Rewrite the onboarding guide for new contributors", "Compare storage options for the archive migration",
                "Reply to the design feedback about the schedule page"
            ]
        )
    }

    let snapshot: TaskWidgetSnapshot
    let date: Date

    private struct Plan {
        let title: String
        let minutes: Int
        var steps: [TaskStep] = []
    }

    init(_ state: State, titles: Titles, calendar: Calendar) throws {
        guard let day = calendar.date(from: DateComponents(year: 2026, month: 1, day: 5)) else {
            throw CocoaError(.fileWriteUnknown)
        }
        func time(_ hour: Double) -> Date { day.addingTimeInterval(hour * 3_600) }
        let clock = ManualFocusClock(initialDate: time(state == .early ? 4 : 7))
        let engine = PomodoroEngine(
            clock: clock, store: InMemoryFocusStore(), settings: FocusSettings(endBehavior: .keepCounting)
        )
        let ids = Self.plans(state, titles: titles).compactMap { plan in
            engine.addTask(
                title: plan.title, deadline: time(23), userOverrideMinutes: plan.minutes, calendar: calendar, steps: plan.steps
            )?.id
        }
        engine.setTodayTaskOrder(ids, calendar: calendar)

        func focus(_ index: Int, from hour: Double, minutes: Double) {
            clock.set(time(hour))
            engine.startWidgetTask(ids[index])
            clock.advance(by: minutes * 60)
            engine.tick()
            engine.stopFocusSession()
        }
        switch state {
        case .empty, .notStarted:
            clock.set(time(7.5))
        case .firstSession:
            focus(0, from: 8.5, minutes: 25)
        case .twelveSessions:
            // The widest headline: two digits before the longer plural.
            for index in 0..<12 { focus(index % 3, from: 7 + Double(index), minutes: 25) }
        default:
            if state == .early { focus(0, from: 4 + 2.0 / 3, minutes: 25) }
            focus(0, from: 8.5, minutes: 25)
            focus(0, from: 9, minutes: 25)
            focus(2, from: 10 + 2.0 / 3, minutes: 25)
            focus(3, from: 11 + 1.0 / 6, minutes: 25)
            focus(3, from: 11 + 2.0 / 3, minutes: 35)
            engine.completeWidgetTask(ids[3])
            switch state {
            case .running, .longTitles:
                clock.set(time(13.25))
                engine.startWidgetTask(ids[0])
            case .overtime:
                clock.set(time(12.75))
                engine.startWidgetTask(ids[0])
            default: break
            }
            clock.set(time(13.45))
        }
        date = clock.now()
        snapshot = engine.taskWidgetSnapshot()
    }

    private static func plans(_ state: State, titles: Titles) -> [Plan] {
        if state == .empty { return [] }
        let names = state == .longTitles ? titles.long : titles.regular
        var plans = zip(names, [100, 50, 75, 50, 25, 25]).map { Plan(title: $0, minutes: $1) }
        guard state == .stepsAndMore else { return Array(plans.prefix(4)) }
        plans[1].steps = [
            TaskStep(title: "Warm up", isDone: true, order: 0), TaskStep(title: "Intervals", order: 1),
            TaskStep(title: "Stretch", order: 2)
        ]
        return plans
    }
}
#endif
