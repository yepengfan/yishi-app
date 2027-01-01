#if DEBUG
import Foundation
import YishiCore

/// Snapshots for the Today widget captures. Each one is built by driving a real engine through the day.
@MainActor
struct TodayWidgetFixture {
    enum State: String, CaseIterable {
        case normal, running, overtime, stepsAndMore, longTitles, early, notStarted, empty, firstSession, twelveSessions
        case allDone, allDoneRunning, justDone, lastJustDone

        /// The hour of the timer that still runs in the picture.
        fileprivate var lastStart: Double? {
            switch self {
            case .running, .longTitles: 13.25
            case .overtime: 12.75
            default: nil
            }
        }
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

    /// The four days of the approved Lock Screen prototype.
    enum LockScreenState: String, CaseIterable {
        case notStarted, someSessions, running, busy

        /// Start hour and minutes of each block. The 12 minutes are an early stop, the 42 minutes run into overtime.
        fileprivate var blocks: [(start: Double, minutes: Double)] {
            let morning: [(Double, Double)] = [(9, 25), (9 + 2.0 / 3, 12), (10.5, 25)]
            return switch self {
            case .notStarted: []
            case .someSessions: morning
            case .running: morning + [(13.5, 25)]
            case .busy:
                [(8.5, 25), (9, 25), (9.5, 25), (10.5, 42), (11 + 1.0 / 3, 25), (13.5, 25), (14, 25), (14.5, 25), (16, 25),
                 (17, 25), (20, 25), (20.5, 25)]
            }
        }

        fileprivate var now: Double {
            switch self {
            case .notStarted: 8 + 2.0 / 3
            case .someSessions: 11 + 1.0 / 3
            case .running: 14 + 7.0 / 12
            case .busy: 21 + 2.0 / 3
            }
        }
    }

    private struct Plan {
        let title: String
        let minutes: Int
        var steps: [TaskStep] = []
    }

    private static func day(in calendar: Calendar) throws -> Date {
        guard let day = calendar.date(from: DateComponents(year: 2026, month: 1, day: 5)) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return day
    }

    init(_ state: LockScreenState, calendar: Calendar) throws {
        let day = try Self.day(in: calendar)
        let clock = ManualFocusClock(initialDate: day)
        let engine = PomodoroEngine(
            clock: clock, store: InMemoryFocusStore(), settings: FocusSettings(endBehavior: .keepCounting)
        )
        guard let task = engine.addTask(title: Titles.english.regular[0]) else { throw CocoaError(.fileWriteUnknown) }
        for block in state.blocks {
            clock.set(day.addingTimeInterval(block.start * 3_600))
            engine.startWidgetTask(task.id)
            clock.advance(by: block.minutes * 60)
            engine.tick()
            engine.stopFocusSession()
        }
        if state == .running {
            clock.set(day.addingTimeInterval((14 + 17.0 / 60) * 3_600))
            engine.startWidgetTask(task.id)
        }
        clock.set(day.addingTimeInterval(state.now * 3_600))
        date = clock.now()
        snapshot = engine.taskWidgetSnapshot()
    }

    init(_ state: State, titles: Titles, calendar: Calendar) throws {
        let day = try Self.day(in: calendar)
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
        case .allDone, .allDoneRunning, .lastJustDone:
            Self.finish(ids, in: engine, clock: clock, day: day, state: state)
        default:
            if state == .early { focus(0, from: 4 + 2.0 / 3, minutes: 25) }
            focus(0, from: 8.5, minutes: 25)
            focus(0, from: 9, minutes: 25)
            focus(2, from: 10 + 2.0 / 3, minutes: 25)
            focus(3, from: 11 + 1.0 / 6, minutes: 25)
            focus(3, from: 11 + 2.0 / 3, minutes: 35)
            engine.completeWidgetTask(ids[3])
            if let start = state.lastStart {
                clock.set(time(start))
                engine.startWidgetTask(ids[0])
            }
            clock.set(time(13.45))
            if state == .justDone { engine.completeWidgetTask(ids[1], calendar: calendar) }
        }
        date = clock.now()
        snapshot = engine.taskWidgetSnapshot()
    }

    private static func finish(
        _ ids: [UUID], in engine: PomodoroEngine, clock: ManualFocusClock, day: Date, state: State
    ) {
        for (index, id) in ids.enumerated() {
            clock.set(day.addingTimeInterval((9 + 2 * Double(index)) * 3_600))
            engine.startWidgetTask(id)
            clock.advance(by: 1_500)
            engine.completeWidgetTask(id)
        }
        if state == .lastJustDone { return }
        clock.set(day.addingTimeInterval(18.6 * 3_600))
        guard state == .allDoneRunning,
              let task = engine.addTask(title: "Tomorrow", deadline: day.addingTimeInterval(36 * 3_600)) else { return }
        clock.set(day.addingTimeInterval(21.2 * 3_600))
        engine.startWidgetTask(task.id)
        clock.advance(by: 600)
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
