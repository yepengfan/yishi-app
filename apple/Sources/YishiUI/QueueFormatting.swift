import Foundation
import YishiCore

/// Pure formatting helpers for Budgeted Queue cards, sheets, and Planning soft candidates.
public enum QueueFormatting {
    /// Formats a minute count concisely (`0m`, `25m`, `3h`, `1h 15m`).
    public static func compactMinutes(_ minutes: Int) -> String {
        let clamped = max(0, minutes)
        if clamped < 60 {
            return "\(clamped)m"
        }
        let hours = clamped / 60
        let remainder = clamped % 60
        if remainder == 0 {
            return "\(hours)h"
        }
        return "\(hours)h \(remainder)m"
    }

    public static func cadencePillText(_ cadence: BudgetCadence) -> String {
        switch cadence {
        case .daily:
            return "每天 \(compactMinutes(cadence.targetMinutes))"
        case .weekly:
            return "每周 \(compactMinutes(cadence.targetMinutes))"
        }
    }

    public static func cycleStatText(for evaluation: BudgetedQueueEvaluation) -> String {
        if evaluation.isBudgetMet {
            return evaluation.queue.cadence.isDaily ? "今日达标" : "本周达标"
        }
        return "\(compactMinutes(evaluation.cycleSpentMinutes)) / \(compactMinutes(evaluation.cycleTargetMinutes))"
    }

    public static func remainingBudgetLabel(for evaluation: BudgetedQueueEvaluation) -> String {
        let prefix = evaluation.queue.cadence.isDaily ? "今日剩" : "本周剩"
        return "\(prefix) \(compactMinutes(evaluation.remainingCycleMinutes))"
    }

    public static func dailyWeeklyRollupText(for evaluation: BudgetedQueueEvaluation) -> String? {
        guard evaluation.queue.cadence.isDaily else { return nil }
        let spent = compactMinutes(evaluation.weeklySpentMinutes)
        let target = compactMinutes(evaluation.weeklyTargetMinutes)
        return "本周累计 \(spent) / 折合 \(target)"
    }

    public static func cadenceConversionHint(for cadence: BudgetCadence) -> String {
        switch cadence {
        case .daily:
            return "折合每周 \(compactMinutes(cadence.weeklyEquivalentMinutes))"
        case .weekly:
            return "约每天 \(compactMinutes(cadence.dailyEquivalentMinutes))"
        }
    }

    public static func itemSpentLabel(for item: QueueItem) -> String {
        let minutes = item.roundedSpentMinutes
        return minutes > 0 ? "已专注 \(compactMinutes(minutes))" : "尚未计时"
    }

    public static func accentName(for token: QueueAccentToken) -> String {
        switch token {
        case .terracotta: "陶土红"
        case .sage: "鼠尾草"
        case .slate: "板岩蓝"
        case .amber: "暖沙金"
        case .mist: "静雾灰"
        }
    }
}
