import Foundation
import Testing
@testable import YishiCore

/// The order inside the urgent tasks, the overdue tasks, and the work an open task still needs.
@MainActor
struct TaskRankingTests {
    private let now = Date(timeIntervalSince1970: 1_767_603_600) // 2026-01-05 09:00 UTC

    @Test func theMoreImportantUrgentTaskIsFirstForAnyID() {
        expectOrder(["Core", "Important", "Just important"], of: [
            urgent("Just important", importance: 0.55), urgent("Important", importance: 0.72), urgent("Core", importance: 0.85)
        ])
    }

    @Test func smallerSlackComesBeforeImportance() {
        expectOrder(["Long", "Core"], of: [
            urgent("Core", importance: 0.85, minutes: 30), urgent("Long", importance: 0.55, minutes: 90)
        ])
    }

    @Test func theSameSlackAndImportanceGoByDueDate() {
        // Up to four hours before the deadline, one hour of time gives half an hour of focus.
        expectOrder(["Sooner", "Later"], of: [
            urgent("Later", importance: 0.72, dueIn: 3, minutes: 60), urgent("Sooner", importance: 0.72, dueIn: 2, minutes: 30)
        ])
    }

    @Test func normalUrgentTasksFollowTheSameOrder() {
        expectOrder(["Higher", "Lower"], of: [urgent("Lower", importance: 0.1), urgent("Higher", importance: 0.4)])
    }

    @Test func equalTasksGoByCreationThenByID() throws {
        let low = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let high = try #require(UUID(uuidString: "f0000000-0000-0000-0000-000000000001"))
        let older = urgent("Older", importance: 0.72, id: high, created: -100)
        let newer = urgent("Newer", importance: 0.72, id: low, created: -50)
        #expect(plan([newer, older]).map(\.task.title) == ["Older", "Newer"])
        let first = urgent("First", importance: 0.72, id: low), second = urgent("Second", importance: 0.72, id: high)
        #expect(plan([second, first]).map(\.task.title) == ["First", "Second"])
        #expect(plan([first, second]).map(\.task.title) == ["First", "Second"])
    }

    @Test func amongOverdueTasksImportanceComesBeforeTheWorkLeftAndTheDelay() {
        expectOrder(["Core, one week late", "Huge, one minute late"], of: [
            urgent("Huge, one minute late", importance: 0.55, dueIn: -1.0 / 60, minutes: 600),
            urgent("Core, one week late", importance: 0.95, dueIn: -7 * 24, minutes: 15)
        ])
        expectOrder(["Core, one minute late", "Minor, one week late"], of: [
            urgent("Minor, one week late", importance: 0.55, dueIn: -7 * 24),
            urgent("Core, one minute late", importance: 0.95, dueIn: -1.0 / 60)
        ])
    }

    @Test func overdueTasksOfTheSameImportanceGoByTheLongestDelay() {
        expectOrder(["Five days", "One day", "One hour"], of: [
            urgent("One hour", importance: 0.72, dueIn: -1, minutes: 600),
            urgent("Five days", importance: 0.72, dueIn: -120, minutes: 5),
            urgent("One day", importance: 0.72, dueIn: -24)
        ])
    }

    @Test func aRecalculatedWidgetKeepsTheOverdueOrder() {
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore(
            initialSnapshot: FocusStoreSnapshot(tasks: [
                urgent("Huge", importance: 0.55, dueIn: 1, minutes: 600), urgent("Core", importance: 0.95, dueIn: 2, minutes: 15)
            ])
        ))
        let later = now.addingTimeInterval(3 * 3_600)
        let widget = engine.taskWidgetSnapshot().recalculated(at: later, calendar: .current)
        #expect(widget.tasks.map(\.title) == ["Core", "Huge"])
        #expect(engine.rankedPlan(at: later).map(\.task.title) == ["Core", "Huge"])
    }

    /// The number made from the id still separates the dots.
    @Test func theIDMovesOnlyTheDot() {
        let tasks = (0..<20).map { _ in urgent("Same", importance: 0.72) } + (0..<20).map { index in
            TaskItem(title: "Undated", createdAt: now.addingTimeInterval(Double(index)))
        }
        let ranked = plan(tasks)
        #expect(Set(ranked.prefix(20).map(\.radarX)).count > 10)
        #expect(Set(ranked.prefix(20).map(\.urgencyScore)).count == 1)
        #expect(ranked.suffix(20).map(\.task.createdAt) == tasks.suffix(20).map(\.createdAt))
    }

    @Test(arguments: [(120, 100.0, 25.0), (120, 120, 25), (120, 500, 25), (120, 30, 90), (50, 25, 25), (50, 60, 25)])
    func anOpenTaskNeverNeedsLessThanOneBlock(estimate: Int, spent: Double, left: Double) throws {
        let task = urgent("Report", importance: 0.72, minutes: estimate)
        let result = try #require(plan([task], [session(task, minutes: spent)]).first).estimate
        #expect(result.remainingMinutes == left)
        #expect(result.actualSpentMinutes == spent)
        #expect(result.activeEstimateMinutes == estimate)
    }

    /// A person who says that a task takes ten minutes sees ten minutes, also after they are used up.
    @Test(arguments: [0.0, 5, 10, 60])
    func anEstimateBelowOneBlockIsTheLeastWorkLeft(spent: Double) throws {
        let task = urgent("Call", importance: 0.72, minutes: 10)
        #expect(try #require(plan([task], [session(task, minutes: spent)]).first).estimate.remainingMinutes == 10)
    }

    @Test(arguments: [3.0, 6, 8])
    func aTaskPastItsEstimateStaysUrgentNearItsDeadline(hours: Double) throws {
        let task = urgent("Report", importance: 0.72, dueIn: hours, minutes: 50)
        let result = try #require(plan([task], [session(task, minutes: 120)]).first)
        #expect(result.slackStatus == .guardRail)
        #expect(result.quadrant == .q1)
    }

    private func urgent(
        _ title: String, importance: Double, dueIn hours: Double = 3, minutes: Int = 60,
        id: UUID = UUID(), created: TimeInterval = 0
    ) -> TaskItem {
        TaskItem(
            id: id, title: title, importanceScore: importance, deadline: now.addingTimeInterval(hours * 3_600),
            userOverrideMinutes: minutes, createdAt: now.addingTimeInterval(created)
        )
    }

    private func session(_ task: TaskItem, minutes: Double) -> FocusSession {
        FocusSession(
            taskID: task.id, taskTitle: task.title, startedAt: now.addingTimeInterval(-minutes * 60 - 60), endedAt: now,
            plannedSeconds: 1_500, actualSeconds: minutes * 60, outcome: .interrupted
        )
    }

    private func plan(_ tasks: [TaskItem], _ sessions: [FocusSession] = []) -> [PlannedTaskEvaluation] {
        PlanningEngine.evaluate(tasks: tasks, sessions: sessions, now: now)
    }

    /// The ids are new in every round, so an order that depends on them cannot pass.
    private func expectOrder(_ expected: [String], of tasks: [TaskItem], _ location: SourceLocation = #_sourceLocation) {
        let wrong = (0..<100).count { _ in
            plan(tasks.map { task in
                TaskItem(
                    title: task.title, importanceScore: task.importanceScore, deadline: task.deadline,
                    userOverrideMinutes: task.userOverrideMinutes, createdAt: task.createdAt
                )
            }).map(\.task.title) != expected
        }
        #expect(wrong == 0, "wrong order in \(wrong) of 100 rounds", sourceLocation: location)
    }
}
