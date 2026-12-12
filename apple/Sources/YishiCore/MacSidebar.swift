import Foundation

/// Stores visibility and the last visible sidebar layout in one local preference.
public enum MacSidebarState: String, Sendable {
    case full
    case rail
    case hiddenFull
    case hiddenRail

    public static let devicePreferenceKey = "macSidebarState"

    public static func restored(scene: String?, deviceDefault: Self) -> Self {
        scene.flatMap(Self.init(rawValue:)) ?? deviceDefault
    }

    public func visibilityChange(to visible: Bool) -> Self? {
        guard visible != isVisible else { return nil }
        return settingVisible(visible)
    }

    public var isVisible: Bool {
        self == .full || self == .rail
    }

    public var usesRail: Bool {
        self == .rail || self == .hiddenRail
    }

    public func settingVisible(_ visible: Bool) -> Self {
        if visible {
            return usesRail ? .rail : .full
        }
        return usesRail ? .hiddenRail : .hiddenFull
    }

    public func togglingRail() -> Self {
        guard isVisible else { return self }
        return usesRail ? .full : .rail
    }
}

public enum MacSidebarDestination: Hashable, Sendable {
    case planning
    case queueOverview
    case settings
    case queue(UUID)

    public var queueID: UUID? {
        if case .queue(let id) = self { return id }
        return nil
    }

    public init?(url: URL) {
        guard url.scheme == "yishi" else { return nil }
        switch url.host {
        case "planning", "tasks": self = .planning
        case "queue": self = .queueOverview
        default: return nil
        }
    }
}

extension PomodoroEngine {
    public var sidebarPlanningBadge: String {
        tasks.count(where: \.isOpenForPlanning).formatted()
    }
}

extension BudgetedQueueEvaluation {
    public var sidebarBudgetText: String {
        FocusText.budgetProgress(spent: cycleSpentMinutes, target: cycleTargetMinutes)
    }
}

extension WeeklyQueueBudgetSummary {
    public var sidebarBudgetText: String {
        FocusText.budgetProgress(spent: totalWeeklySpentMinutes, target: totalWeeklyTargetMinutes)
    }
}
