import Foundation
import Testing
@testable import YishiCore

struct OptionalQueueBudgetTests {
    @Test("Queue suggestions fill spare slots by creation order after unmet budgets")
    func unbudgetedQueueRanking() {
        let calendar = Calendar(identifier: .iso8601)
        let now = Date(timeIntervalSince1970: 1_797_249_600)
        func queue(_ name: String, age: TimeInterval, daily: Bool = false, hasBudget: Bool = true) -> BudgetedQueue {
            BudgetedQueue(
                name: name, cadence: daily ? .daily(targetMinutes: 30) : .weekly(targetMinutes: 60),
                items: [QueueItem(title: name, createdAt: now)],
                createdAt: now.addingTimeInterval(-age), hasBudget: hasBudget
            )
        }
        let oldest = queue("Practice", age: 60, hasBudget: false)
        let newer = queue("Sketch", age: 30, daily: true, hasBudget: false)
        let weekly = queue("Reading", age: 0)
        let daily = queue("Study", age: 0, daily: true)
        let evaluations = BudgetedQueueEngine.evaluateAll(
            queues: [newer, weekly, oldest, daily], sessions: [], now: now, calendar: calendar
        )
        func candidates(excluding ids: Set<UUID> = [], freeMinutes: Int = 15) -> [UUID] {
            BudgetedQueueEngine.planningCandidates(
                from: evaluations.filter { !ids.contains($0.id) }, todayFreeMinutes: freeMinutes
            ).map(\.id)
        }
        #expect(candidates() == [daily.id, weekly.id])
        #expect(candidates(excluding: [daily.id]) == [weekly.id, oldest.id])
        #expect(candidates(excluding: [daily.id, weekly.id]) == [oldest.id, newer.id])
        #expect(candidates(freeMinutes: 14).isEmpty)
    }

    @Test("Weekly totals and counts exclude unbudgeted queues even with focus time")
    func unbudgetedQueueSummary() {
        let calendar = Calendar(identifier: .iso8601)
        let now = Date(timeIntervalSince1970: 1_797_249_600)
        let budgeted = BudgetedQueue(name: "Reading", cadence: .weekly(targetMinutes: 60), createdAt: now)
        let item = QueueItem(title: "Scales", createdAt: now)
        let practice = BudgetedQueue(
            name: "Practice", cadence: .daily(targetMinutes: 10), items: [item], createdAt: now, hasBudget: false
        )
        let session = FocusSession(
            taskID: item.id, taskTitle: item.title, startedAt: now.addingTimeInterval(-2400), endedAt: now,
            plannedSeconds: 2400, actualSeconds: 2400, outcome: .completed, queueID: practice.id, queueItemID: item.id
        )
        let evaluations = BudgetedQueueEngine.evaluateAll(
            queues: [practice, budgeted], sessions: [session], now: now, calendar: calendar
        )
        #expect(evaluations[0].weeklySpentMinutes == 40)
        #expect(!evaluations[0].isBudgetMet)
        #expect(BudgetedQueueEngine.weeklySummary(from: [evaluations[0]]) == .empty)
        let summary = BudgetedQueueEngine.weeklySummary(from: evaluations)
        #expect(summary.totalWeeklySpentMinutes == 0)
        #expect(summary.totalWeeklyTargetMinutes == 60)
        #expect(summary.activeQueueCount == 1)
        #expect(summary.metQueueCount == 0)
        #expect(summary.unmetQueueCount == 0)
        #expect(summary.sidebarBudgetText == FocusText.budgetProgress(spent: 0, target: 60))
    }
}
