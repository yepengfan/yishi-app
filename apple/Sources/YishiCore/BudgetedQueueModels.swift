import Foundation

/// Rolling time-budget cadence for a themed recurring queue.
public enum BudgetCadence: Codable, Sendable, Hashable {
    case weekly(targetMinutes: Int)
    case daily(targetMinutes: Int)

    public static let minTargetMinutes: Int = 5
    public static let maxDailyMinutes: Int = 240
    public static let maxWeeklyMinutes: Int = 1260

    public var targetMinutes: Int {
        switch self {
        case .weekly(let minutes):
            return Self.clampedMinutes(minutes, isDaily: false)
        case .daily(let minutes):
            return Self.clampedMinutes(minutes, isDaily: true)
        }
    }

    public var isDaily: Bool {
        if case .daily = self { return true }
        return false
    }

    /// Unified weekly equivalent so daily queues roll up seamlessly into the weekly summary.
    public var weeklyEquivalentMinutes: Int {
        switch self {
        case .weekly:
            return targetMinutes
        case .daily:
            return targetMinutes * 7
        }
    }

    /// Approximate daily equivalent rounded to the nearest whole minute.
    public var dailyEquivalentMinutes: Int {
        switch self {
        case .daily:
            return targetMinutes
        case .weekly:
            return max(Self.minTargetMinutes, Int((Double(targetMinutes) / 7.0).rounded()))
        }
    }

    /// Converts between weekly and daily cadences with clean 5-minute step rounding when going weekly -> daily.
    public func converted(toDaily: Bool) -> BudgetCadence {
        if toDaily == isDaily {
            return self
        }
        if toDaily {
            let rawDaily = Double(targetMinutes) / 7.0
            let stepped = Int((rawDaily / 5.0).rounded()) * 5
            return .daily(targetMinutes: Self.clampedMinutes(max(5, stepped), isDaily: true))
        }
        return .weekly(targetMinutes: Self.clampedMinutes(targetMinutes * 7, isDaily: false))
    }

    /// Deterministic local-calendar cycle bounds (`Monday 00:00` for weekly, `today 00:00` for daily).
    public func periodBounds(for referenceDate: Date, calendar: Calendar = .current) -> DateInterval {
        switch self {
        case .daily:
            return Self.dayBounds(for: referenceDate, calendar: calendar)
        case .weekly:
            return Self.weekBounds(for: referenceDate, calendar: calendar)
        }
    }

    /// Local day interval `[today 00:00, tomorrow 00:00)`.
    public static func dayBounds(for referenceDate: Date, calendar: Calendar = .current) -> DateInterval {
        let dayStart = calendar.startOfDay(for: referenceDate)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)
            ?? dayStart.addingTimeInterval(86_400)
        return DateInterval(start: dayStart, end: dayEnd)
    }

    /// Local ISO-style Monday-start week interval `[Monday 00:00, next Monday 00:00)`,
    /// independent of locale `firstWeekday`.
    public static func weekBounds(for referenceDate: Date, calendar: Calendar = .current) -> DateInterval {
        let dayStart = calendar.startOfDay(for: referenceDate)
        let weekday = calendar.component(.weekday, from: dayStart) // Gregorian: 1=Sun, 2=Mon, ..., 7=Sat
        let daysSinceMonday = (weekday + 5) % 7
        let weekStart = calendar.date(byAdding: .day, value: -daysSinceMonday, to: dayStart)
            ?? dayStart.addingTimeInterval(TimeInterval(-daysSinceMonday * 86_400))
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart)
            ?? weekStart.addingTimeInterval(7 * 86_400)
        return DateInterval(start: weekStart, end: weekEnd)
    }

    private static func clampedMinutes(_ minutes: Int, isDaily: Bool) -> Int {
        let upper = isDaily ? maxDailyMinutes : maxWeeklyMinutes
        return min(upper, max(minTargetMinutes, minutes))
    }
}

/// Semantic Palette D / Palette A accent token assigned to a budgeted queue.
public enum QueueAccentToken: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case terracotta
    case sage
    case slate
    case amber
    case mist

    public var id: String { rawValue }
}

/// Minimal ordered item inside a themed budgeted queue (zero forced page counts or estimates).
public struct QueueItem: Identifiable, Codable, Sendable, Hashable {
    public let id: UUID
    public var title: String
    public var notes: String?
    public var spentSeconds: TimeInterval
    public var isCompleted: Bool
    public var completedAt: Date?
    public let createdAt: Date
    private var storedSteps: [TaskStep]?

    public var steps: [TaskStep] {
        get { storedSteps ?? [] }
        set { storedSteps = newValue.isEmpty ? nil : newValue }
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, notes, spentSeconds, isCompleted, completedAt, createdAt
        case storedSteps = "steps"
    }

    public init(
        id: UUID = UUID(),
        title: String,
        notes: String? = nil,
        spentSeconds: TimeInterval = 0,
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        createdAt: Date = Date(),
        steps: [TaskStep] = []
    ) {
        self.id = id
        self.title = title
        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = trimmedNotes?.isEmpty == true ? nil : trimmedNotes
        self.spentSeconds = max(0, spentSeconds)
        self.isCompleted = isCompleted || completedAt != nil
        self.completedAt = completedAt
        self.createdAt = createdAt
        self.storedSteps = steps.isEmpty ? nil : steps.orderedSteps()
    }

    public var spentMinutes: Double {
        spentSeconds / 60.0
    }

    public var roundedSpentMinutes: Int {
        Int((spentSeconds / 60.0).rounded())
    }
}

/// Independent themed priority queue with an optional daily or weekly time budget.
public struct BudgetedQueue: Identifiable, Codable, Sendable, Hashable {
    public let id: UUID
    public var name: String
    public var cadence: BudgetCadence
    public var accent: QueueAccentToken
    public var items: [QueueItem]
    public let createdAt: Date
    // Missing in older snapshots. Keep the cadence so disabling a budget preserves the saved duration.
    private var budgetDisabled: Bool?

    public var hasBudget: Bool {
        get { budgetDisabled != true }
        set { budgetDisabled = newValue ? nil : true }
    }

    public init(
        id: UUID = UUID(),
        name: String,
        cadence: BudgetCadence,
        accent: QueueAccentToken = .terracotta,
        items: [QueueItem] = [],
        createdAt: Date = Date(),
        hasBudget: Bool = true
    ) {
        self.id = id
        self.name = name
        self.cadence = cadence
        self.accent = accent
        self.items = items
        self.createdAt = createdAt
        self.budgetDisabled = hasBudget ? nil : true
    }

    /// Ordered incomplete items waiting to be progressed.
    public var openItems: [QueueItem] {
        items.filter { !$0.isCompleted }
    }

    /// Completed items ordered newest-first.
    public var completedItems: [QueueItem] {
        items
            .filter(\.isCompleted)
            .sorted { lhs, rhs in
                let lhsDate = lhs.completedAt ?? lhs.createdAt
                let rhsDate = rhs.completedAt ?? rhs.createdAt
                if lhsDate != rhsDate {
                    return lhsDate > rhsDate
                }
                return lhs.id.uuidString < rhs.id.uuidString
            }
    }

    /// The single active head item exposed on the main Queue card.
    public var headItem: QueueItem? {
        items.first(where: { !$0.isCompleted })
    }

    /// Number of queued items sitting behind the head item.
    public var backlogCount: Int {
        max(0, openItems.count - 1)
    }
}

/// Transient notice emitted when completing a queue head item so the Queue tab can present a 3.5s Undo bar.
public struct CompletedQueueItemUndoNotice: Equatable, Identifiable, Sendable {
    public static let defaultDisplayDuration: TimeInterval = 3.5

    public let id: UUID
    public let queueID: UUID
    public let queueName: String
    public let itemID: UUID
    public let itemTitle: String
    public let previousIndex: Int
    public let wasSelectedForFocus: Bool
    public let completedAt: Date

    public init(
        id: UUID = UUID(),
        queueID: UUID,
        queueName: String,
        itemID: UUID,
        itemTitle: String,
        previousIndex: Int,
        wasSelectedForFocus: Bool = false,
        completedAt: Date
    ) {
        self.id = id
        self.queueID = queueID
        self.queueName = queueName
        self.itemID = itemID
        self.itemTitle = itemTitle
        self.previousIndex = max(0, previousIndex)
        self.wasSelectedForFocus = wasSelectedForFocus
        self.completedAt = completedAt
    }

    public func remainingDisplaySeconds(
        at now: Date,
        duration: TimeInterval = Self.defaultDisplayDuration
    ) -> TimeInterval {
        let elapsed = max(0, now.timeIntervalSince(completedAt))
        return max(0, duration - elapsed)
    }

    public func isExpired(
        at now: Date,
        duration: TimeInterval = Self.defaultDisplayDuration
    ) -> Bool {
        remainingDisplaySeconds(at: now, duration: duration) <= 0
    }
}

/// Resolved target currently bound to the Focus tab (either a discrete Task or a BudgetedQueue item).
public enum FocusTarget: Equatable, Sendable {
    case task(TaskItem)
    case queueItem(queue: BudgetedQueue, item: QueueItem)

    public var title: String {
        switch self {
        case .task(let task): task.title
        case .queueItem(_, let item): item.title
        }
    }

    public var isQueueItem: Bool {
        if case .queueItem = self { return true }
        return false
    }
}
