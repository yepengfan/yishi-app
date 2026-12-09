import Foundation
import Testing
import YishiCore
@testable import YishiUI

@Suite("QueuePresentation & Layout")
struct QueuePresentationTests {
    @Test("Compact duration formatting renders concise hours and minutes")
    func compactMinuteFormatting() {
        #expect(QueueFormatting.compactMinutes(0) == "0m")
        #expect(QueueFormatting.compactMinutes(25) == "25m")
        #expect(QueueFormatting.compactMinutes(60) == "1h")
        #expect(QueueFormatting.compactMinutes(75) == "1h 15m")
        #expect(QueueFormatting.compactMinutes(180) == "3h")
    }

    @Test("Cadence pills, weekly rollups, and conversion hints reflect daily vs weekly semantics")
    func cadenceAndEvaluationFormatting() {
        let now = Date(timeIntervalSince1970: 1_765_270_800)
        let dailyQueue = BudgetedQueue(
            name: "英语精听",
            cadence: .daily(targetMinutes: 25),
            accent: .sage,
            items: [QueueItem(title: "Economist", spentSeconds: 40 * 60, createdAt: now)],
            createdAt: now
        )
        let dailyUnmet = BudgetedQueueEngine.evaluate(
            queue: dailyQueue,
            sessions: [],
            now: now
        )
        #expect(QueueFormatting.cadencePillText(dailyQueue.cadence) == "每天 25m")
        #expect(QueueFormatting.cadenceConversionHint(for: dailyQueue.cadence) == "折合每周 2h 55m")
        #expect(QueueFormatting.cycleStatText(for: dailyUnmet) == "0m / 25m")
        #expect(QueueFormatting.remainingBudgetLabel(for: dailyUnmet) == "今日剩 25m")
        #expect(QueueFormatting.dailyWeeklyRollupText(for: dailyUnmet) == "本周累计 0m / 折合 2h 55m")

        let metSession = FocusSession(
            taskID: dailyQueue.items[0].id,
            taskTitle: "Economist",
            startedAt: now.addingTimeInterval(-30 * 60),
            endedAt: now.addingTimeInterval(-5 * 60),
            plannedSeconds: 25 * 60,
            actualSeconds: 25 * 60,
            outcome: .completed,
            queueID: dailyQueue.id,
            queueItemID: dailyQueue.items[0].id
        )
        let dailyMet = BudgetedQueueEngine.evaluate(
            queue: dailyQueue,
            sessions: [metSession],
            now: now
        )
        #expect(QueueFormatting.cycleStatText(for: dailyMet) == "今日达标")

        let weeklyQueue = BudgetedQueue(
            name: "读书",
            cadence: .weekly(targetMinutes: 180),
            accent: .terracotta,
            items: [QueueItem(title: "DDIA", createdAt: now)],
            createdAt: now
        )
        let weeklyEval = BudgetedQueueEngine.evaluate(
            queue: weeklyQueue,
            sessions: [],
            now: now
        )
        #expect(QueueFormatting.cadencePillText(weeklyQueue.cadence) == "每周 3h")
        #expect(QueueFormatting.dailyWeeklyRollupText(for: weeklyEval) == nil)
    }

    @Test("iOS Queue card trailing inset preserves generous clearance for native A-Z Contacts index rail")
    func iOSTrailingClearanceExceedsLeadingInset() {
        #expect(QueueScreenLayout.iOSCardTrailingInset >= 26)
        #expect(QueueScreenLayout.iOSCardTrailingInset > QueueScreenLayout.cardLeadingInset)
    }
}
