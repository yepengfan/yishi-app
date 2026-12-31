import Foundation
import YishiCore

/// Pure formatting helpers for Budgeted Queue cards, sheets, and Planning soft candidates.
public enum QueueFormatting {
    public static func compactMinutes(_ minutes: Int) -> String {
        FocusText.compactMinutes(minutes)
    }

    public static func cadencePillText(_ cadence: BudgetCadence) -> String {
        switch cadence {
        case .daily:
            return String(localized: "\(compactMinutes(cadence.targetMinutes)) daily", bundle: .module)
        case .weekly:
            return String(localized: "\(compactMinutes(cadence.targetMinutes)) weekly", bundle: .module)
        }
    }

    public static func cycleStatText(for evaluation: BudgetedQueueEvaluation) -> String {
        guard evaluation.queue.hasBudget else {
            return weeklyFocusText(minutes: evaluation.weeklySpentMinutes)
        }
        if evaluation.isBudgetMet {
            return evaluation.queue.cadence.isDaily
                ? String(localized: "Daily target met", bundle: .module)
                : String(localized: "Weekly target met", bundle: .module)
        }
        return FocusText.budgetProgress(spent: evaluation.cycleSpentMinutes, target: evaluation.cycleTargetMinutes)
    }

    /// The Queue page names the period, because the goal is not repeated there.
    static func cardStatText(for evaluation: BudgetedQueueEvaluation) -> String {
        guard evaluation.queue.hasBudget, !evaluation.isBudgetMet else { return cycleStatText(for: evaluation) }
        let progress = periodProgress(spent: evaluation.cycleSpentMinutes, target: evaluation.cycleTargetMinutes)
        return evaluation.queue.cadence.isDaily
            ? String(localized: "Today: \(progress)", bundle: .module)
            : String(localized: "This week: \(progress)", bundle: .module)
    }

    /// Below an hour both numbers are minutes, so the unit is written once.
    private static func periodProgress(spent: Int, target: Int) -> String {
        guard spent < 60, target < 60 else { return FocusText.budgetProgress(spent: spent, target: target) }
        return String(localized: "\(spent) / \(compactMinutes(target))", bundle: .module)
    }

    private static func weeklyFocusText(minutes: Int) -> String {
        let (hours, remainder) = minutes.quotientAndRemainder(dividingBy: 60)
        if hours == 0 {
            return String(localized: "This week: \(remainder)m", bundle: .module)
        }
        if remainder == 0 {
            return String(localized: "This week: \(hours)h", bundle: .module)
        }
        return String(localized: "This week: \(hours)h \(remainder)m", bundle: .module)
    }

    public static func remainingBudgetLabel(for evaluation: BudgetedQueueEvaluation) -> String {
        guard evaluation.queue.hasBudget else { return String(localized: "No budget", bundle: .module) }
        let remaining = compactMinutes(evaluation.remainingCycleMinutes)
        return evaluation.queue.cadence.isDaily
            ? String(localized: "\(remaining) left today", bundle: .module)
            : String(localized: "\(remaining) left this week", bundle: .module)
    }

    public static func dailyWeeklyRollupText(for evaluation: BudgetedQueueEvaluation) -> String? {
        guard evaluation.queue.hasBudget, evaluation.queue.cadence.isDaily else { return nil }
        let spent = compactMinutes(evaluation.weeklySpentMinutes)
        let target = compactMinutes(evaluation.weeklyTargetMinutes)
        return String(localized: "This week: \(spent) of \(target)", bundle: .module)
    }

    public static func cadenceConversionHint(for cadence: BudgetCadence) -> String {
        switch cadence {
        case .daily:
            return String(localized: "Equivalent to \(compactMinutes(cadence.weeklyEquivalentMinutes)) per week", bundle: .module)
        case .weekly:
            return String(localized: "About \(compactMinutes(cadence.dailyEquivalentMinutes)) per day", bundle: .module)
        }
    }

    public static func itemSpentLabel(for item: QueueItem) -> String {
        let minutes = item.roundedSpentMinutes
        return minutes > 0
            ? String(localized: "\(compactMinutes(minutes)) focused", bundle: .module)
            : String(localized: "No focus time yet", bundle: .module)
    }

    public static func accentName(for token: QueueAccentToken) -> String {
        switch token {
        case .terracotta: String(localized: "Terracotta", bundle: .module)
        case .sage: String(localized: "Sage", bundle: .module)
        case .slate: String(localized: "Slate", bundle: .module)
        case .amber: String(localized: "Amber", bundle: .module)
        case .mist: String(localized: "Mist gray", bundle: .module)
        }
    }
}
