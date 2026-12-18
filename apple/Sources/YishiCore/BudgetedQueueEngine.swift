import Foundation

/// Deterministic per-queue budget evaluation at a given reference timestamp.
public struct BudgetedQueueEvaluation: Identifiable, Equatable, Sendable {
    public var id: UUID { queue.id }

    public let queue: BudgetedQueue
    public let cycleSpentSeconds: TimeInterval
    public let cycleSpentMinutes: Int
    public let cycleTargetMinutes: Int
    public let remainingCycleMinutes: Int
    public let cycleProgress: Double
    public let isBudgetMet: Bool
    public let weeklySpentSeconds: TimeInterval
    public let weeklySpentMinutes: Int
    public let weeklyTargetMinutes: Int
    public let remainingBudgetRatio: Double
    public let indexLetter: String

    public var headItem: QueueItem? {
        queue.headItem
    }
}

/// Unified weekly rollup across all weekly and daily queues.
public struct WeeklyQueueBudgetSummary: Equatable, Sendable {
    public let totalWeeklySpentMinutes: Int
    public let totalWeeklyTargetMinutes: Int
    public let activeQueueCount: Int
    public let metQueueCount: Int
    public let unmetQueueCount: Int
    public let progress: Double

    public static let empty = WeeklyQueueBudgetSummary(
        totalWeeklySpentMinutes: 0,
        totalWeeklyTargetMinutes: 0,
        activeQueueCount: 0,
        metQueueCount: 0,
        unmetQueueCount: 0,
        progress: 0
    )
}

/// Contacts-style A-Z section grouping for budgeted queues (`"A"..."Z"`, fallback `"#"`).
public struct BudgetedQueueSection: Identifiable, Equatable, Sendable {
    public var id: String { letter }
    public let letter: String
    public let evaluations: [BudgetedQueueEvaluation]
}

/// Soft planning candidate surfaced below discrete tasks on the Planning tab (never on the radar).
public struct QueuePlanningCandidate: Identifiable, Equatable, Sendable {
    public var id: UUID { queue.id }
    public let queue: BudgetedQueue
    public let headItem: QueueItem
    public let evaluation: BudgetedQueueEvaluation
}

/// Pure deterministic engine computing queue cycle budgets, weekly rollups, Contacts A-Z sections,
/// and quiet soft planning candidates.
public enum BudgetedQueueEngine {
    public static let minimumSoftCandidateFreeMinutes: Int = 15

    /// Derives a stable Contacts-style index letter (`"A"..."Z"`, fallback `"#"`) supporting
    /// both English initials and Chinese Pinyin initials via Foundation string transforms.
    public static func indexLetter(for name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let firstScalar = trimmed.unicodeScalars.first else {
            return "#"
        }

        if let directLetter = asciiUppercaseLetter(from: firstScalar) {
            return directLetter
        }

        let firstCharacterString = String(trimmed.prefix(1))
        let latin = firstCharacterString
            .applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        for scalar in latin.unicodeScalars {
            if let mapped = asciiUppercaseLetter(from: scalar) {
                return mapped
            }
        }

        return "#"
    }

    public static func compareNames(
        _ first: String,
        _ second: String,
        locale: Locale
    ) -> ComparisonResult {
        first.trimmingCharacters(in: .whitespacesAndNewlines).compare(
            second.trimmingCharacters(in: .whitespacesAndNewlines),
            options: [.caseInsensitive, .numeric],
            locale: locale
        )
    }

    /// Evaluates a single queue's current-cycle budget and weekly rollup at `now`.
    public static func evaluate(
        queue: BudgetedQueue,
        sessions: [FocusSession],
        now: Date,
        calendar: Calendar = .current
    ) -> BudgetedQueueEvaluation {
        let cadence = queue.hasBudget ? queue.cadence : nil
        let cycleBounds = cadence?.periodBounds(for: now, calendar: calendar)
        let weekBounds = BudgetCadence.weekBounds(for: now, calendar: calendar)

        var cycleSpentSeconds: TimeInterval = 0
        var weeklySpentSeconds: TimeInterval = 0

        for session in sessions where session.queueID == queue.id {
            if let cycleBounds, session.endedAt >= cycleBounds.start && session.endedAt < cycleBounds.end {
                cycleSpentSeconds += session.actualSeconds
            }
            if session.endedAt >= weekBounds.start && session.endedAt < weekBounds.end {
                weeklySpentSeconds += session.actualSeconds
            }
        }

        let targetMinutes = cadence?.targetMinutes ?? 0
        let targetSeconds = TimeInterval(targetMinutes * 60)
        let isBudgetMet = cadence != nil && cycleSpentSeconds >= targetSeconds
        let cycleSpentMinutes = Int((cycleSpentSeconds / 60.0).rounded())
        let remainingCycleMinutes: Int
        if cadence == nil || isBudgetMet {
            remainingCycleMinutes = 0
        } else {
            let remainingSeconds = max(0, targetSeconds - cycleSpentSeconds)
            remainingCycleMinutes = max(1, Int(ceil(remainingSeconds / 60.0)))
        }
        let cycleProgress = min(1.0, max(0.0, cycleSpentSeconds / max(1.0, targetSeconds)))
        let weeklySpentMinutes = Int((weeklySpentSeconds / 60.0).rounded())
        let weeklyTargetMinutes = cadence?.weeklyEquivalentMinutes ?? 0
        let remainingRatio = Double(remainingCycleMinutes) / Double(max(1, targetMinutes))

        return BudgetedQueueEvaluation(
            queue: queue,
            cycleSpentSeconds: cycleSpentSeconds,
            cycleSpentMinutes: cycleSpentMinutes,
            cycleTargetMinutes: targetMinutes,
            remainingCycleMinutes: remainingCycleMinutes,
            cycleProgress: cycleProgress,
            isBudgetMet: isBudgetMet,
            weeklySpentSeconds: weeklySpentSeconds,
            weeklySpentMinutes: weeklySpentMinutes,
            weeklyTargetMinutes: weeklyTargetMinutes,
            remainingBudgetRatio: remainingRatio,
            indexLetter: indexLetter(for: queue.name)
        )
    }

    /// Evaluates all queues deterministically at `now`.
    public static func evaluateAll(
        queues: [BudgetedQueue],
        sessions: [FocusSession],
        now: Date,
        calendar: Calendar = .current
    ) -> [BudgetedQueueEvaluation] {
        queues.map { evaluate(queue: $0, sessions: sessions, now: now, calendar: calendar) }
    }

    /// Computes unified weekly summary across all weekly and daily queues.
    public static func weeklySummary(from evaluations: [BudgetedQueueEvaluation]) -> WeeklyQueueBudgetSummary {
        let evaluations = evaluations.filter(\.queue.hasBudget)
        guard !evaluations.isEmpty else { return .empty }
        let totalSpent = evaluations.reduce(0) { $0 + $1.weeklySpentMinutes }
        let totalTarget = evaluations.reduce(0) { $0 + $1.weeklyTargetMinutes }
        let metCount = evaluations.filter(\.isBudgetMet).count
        let unmetCount = evaluations.filter { !$0.isBudgetMet && $0.headItem != nil }.count
        let progress = totalTarget > 0 ? min(1.0, Double(totalSpent) / Double(totalTarget)) : 0.0
        return WeeklyQueueBudgetSummary(
            totalWeeklySpentMinutes: totalSpent,
            totalWeeklyTargetMinutes: totalTarget,
            activeQueueCount: evaluations.count,
            metQueueCount: metCount,
            unmetQueueCount: unmetCount,
            progress: progress
        )
    }

    /// Groups queue evaluations into deterministic Apple Contacts `A...Z, #` sections.
    public static func sections(
        from evaluations: [BudgetedQueueEvaluation],
        locale: Locale? = nil
    ) -> [BudgetedQueueSection] {
        let collationLocale = locale ?? Locale(identifier: Bundle.module.preferredLocalizations.first ?? "en")
        let grouped = Dictionary(grouping: evaluations, by: \.indexLetter)
        let sortedLetters = grouped.keys.sorted { lhs, rhs in
            if lhs == "#" { return false }
            if rhs == "#" { return true }
            return lhs < rhs
        }

        return sortedLetters.map { letter in
            let sortedRows = (grouped[letter] ?? []).sorted { lhs, rhs in
                let order = compareNames(lhs.queue.name, rhs.queue.name, locale: collationLocale)
                if order != .orderedSame {
                    return order == .orderedAscending
                }
                if lhs.queue.createdAt != rhs.queue.createdAt {
                    return lhs.queue.createdAt < rhs.queue.createdAt
                }
                return lhs.queue.id.uuidString < rhs.queue.id.uuidString
            }
            return BudgetedQueueSection(letter: letter, evaluations: sortedRows)
        }
    }

    /// Computes today's remaining usable focus minutes from `DayTimelineEngine` free slots (>= 15m).
    public static func todayFreeMinutes(
        now: Date,
        busyEvents: [CalendarEvent],
        hiddenCalendarIDs: Set<String> = [],
        calendar: Calendar = .current
    ) -> Int {
        let filteredBusy = DayTimelineEngine.filteredBusyEvents(
            from: busyEvents,
            hiddenCalendarIDs: hiddenCalendarIDs
        )
        let bounds = DayTimelineEngine.dayBounds(
            for: now,
            events: filteredBusy,
            sessions: [],
            calendar: calendar
        )
        let slots = DayTimelineEngine.freeFocusSlots(
            from: now,
            dayEnd: bounds.upperBound,
            busyEvents: filteredBusy,
            minimumMinutes: minimumSoftCandidateFreeMinutes
        )
        return slots.reduce(0) { $0 + $1.durationMinutes }
    }

    /// Returns at most `maxCount` (default 2) queue head items for Planning.
    /// - When `todayFreeMinutes` is known and `< minimumFreeMinutes`, returns `[]`.
    /// - When `todayFreeMinutes` is `nil` (calendar not authorized/unknown), still surfaces candidates.
    /// - Unmet budgets rank by cadence (daily first), remaining ratio, then remaining minutes.
    /// - Unbudgeted queues fill spare slots in creation order.
    public static func planningCandidates(
        from evaluations: [BudgetedQueueEvaluation],
        todayFreeMinutes: Int? = nil,
        maxCount: Int = 2,
        minimumFreeMinutes: Int = minimumSoftCandidateFreeMinutes
    ) -> [QueuePlanningCandidate] {
        guard maxCount > 0 else { return [] }
        if let todayFreeMinutes, todayFreeMinutes < minimumFreeMinutes {
            return []
        }

        let eligible: [QueuePlanningCandidate] = evaluations.compactMap { eval in
            guard !eval.isBudgetMet, let head = eval.headItem else { return nil }
            return QueuePlanningCandidate(queue: eval.queue, headItem: head, evaluation: eval)
        }

        let ranked = eligible.sorted { lhs, rhs in
            if lhs.queue.hasBudget != rhs.queue.hasBudget {
                return lhs.queue.hasBudget
            }
            if lhs.queue.hasBudget {
                if lhs.queue.cadence.isDaily != rhs.queue.cadence.isDaily {
                    return lhs.queue.cadence.isDaily
                }
                if abs(lhs.evaluation.remainingBudgetRatio - rhs.evaluation.remainingBudgetRatio) > 1e-9 {
                    return lhs.evaluation.remainingBudgetRatio > rhs.evaluation.remainingBudgetRatio
                }
                if lhs.evaluation.remainingCycleMinutes != rhs.evaluation.remainingCycleMinutes {
                    return lhs.evaluation.remainingCycleMinutes > rhs.evaluation.remainingCycleMinutes
                }
            }
            if lhs.queue.createdAt != rhs.queue.createdAt {
                return lhs.queue.createdAt < rhs.queue.createdAt
            }
            return lhs.queue.id.uuidString < rhs.queue.id.uuidString
        }

        return Array(ranked.prefix(maxCount))
    }

    private static func asciiUppercaseLetter(from scalar: UnicodeScalar) -> String? {
        let value = scalar.value
        if value >= 65 && value <= 90 { // A-Z
            return String(scalar)
        }
        if value >= 97 && value <= 122, let upper = UnicodeScalar(value - 32) { // a-z
            return String(upper)
        }
        return nil
    }
}
