#if DEBUG
import Foundation
import Testing
@testable import YishiCore

/// The radar UI tests hold the seed task due in 2.5 hours. Late in the evening that deadline is tomorrow.
@MainActor
struct DemoLaunchTimeTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(identifier: "Australia/Brisbane") ?? .gmt
        return calendar
    }()

    @Test(arguments: ["2026-12-22T00:05:00+10:00", "2026-12-22T21:47:00+10:00", "2026-12-22T23:59:00+10:00"])
    func fixedLaunchTimeIgnoresTheTimeOfDay(launch: String) throws {
        let launchDate = try date(launch)
        #expect(start(["--demo-morning"], launchDate) == (try date("2026-12-22T10:00:00+10:00")))
        #expect(start(["--demo-clock=21:47"], launchDate) == (try date("2026-12-22T21:47:00+10:00")))
        #expect(start(["--demo-clock=07:05", "--demo-morning"], launchDate) == (try date("2026-12-22T07:05:00+10:00")))
        #expect(start(["--seed-demo"], launchDate) == nil)
    }

    @Test func eveningSeedPutsTheReceiptsTaskInLaterAndImportantKeepsItOnTheRadar() throws {
        let evening = try #require(start(["--demo-clock=21:47"], try date("2026-12-22T08:00:00+10:00")))
        let engine = seededEngine(at: evening)
        let receipts = FocusSeedData.q3InvoiceTaskID
        #expect(quadrant(of: receipts, in: engine, at: evening) == .q3)
        #expect(groups(engine, at: evening).later.map(\.id).contains(receipts))

        engine.updateImportance(for: receipts, importanceScore: TaskImportancePreset.important.score)

        #expect(quadrant(of: receipts, in: engine, at: evening) == .q1)
        #expect(groups(engine, at: evening).later.map(\.id).contains(receipts))
    }

    @Test(arguments: ["2026-12-22T00:05:00+10:00", "2026-12-22T21:47:00+10:00", "2026-12-22T23:59:00+10:00"])
    func morningSeedKeepsTheRadarTestTasksInToday(launch: String) throws {
        let morning = try #require(start(["--demo-morning"], try date(launch)))
        let engine = seededEngine(at: morning)
        let today = groups(engine, at: morning).today.map(\.id)
        #expect(today.contains(FocusSeedData.q3InvoiceTaskID))
        #expect(today.contains(FocusSeedData.q3DomainTaskID))
        #expect(quadrant(of: FocusSeedData.q3InvoiceTaskID, in: engine, at: morning) == .q3)
    }

    private func start(_ arguments: [String], _ launchDate: Date) -> Date? {
        DemoLaunchTime.start(arguments: arguments, launchDate: launchDate, calendar: calendar)
    }

    private func seededEngine(at now: Date) -> PomodoroEngine {
        PomodoroEngine(
            clock: ManualFocusClock(initialDate: now),
            store: InMemoryFocusStore(initialSnapshot: FocusSeedData.makeInitialSnapshot(now: now))
        )
    }

    private func groups(_ engine: PomodoroEngine, at now: Date) -> PlanningTaskGroups {
        engine.planningTaskGroups(for: engine.rankedPlan(at: now), at: now, calendar: calendar)
    }

    private func quadrant(of id: UUID, in engine: PomodoroEngine, at now: Date) -> EisenhowerQuadrant? {
        engine.rankedPlan(at: now).first { $0.id == id }?.quadrant
    }

    private func date(_ value: String) throws -> Date {
        try Date(value, strategy: .iso8601)
    }
}
#endif
