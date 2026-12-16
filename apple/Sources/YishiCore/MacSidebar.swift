import Foundation

/// The local sidebar visibility preference, independent of temporary layout changes.
public enum MacSidebarState: String, CaseIterable, Sendable {
    case full
    case hidden = "hiddenFull"

    public static let devicePreferenceKey = "macSidebarState"

    public static func restored(scene: String?, deviceDefault: String) -> Self {
        scene.flatMap(restoredValue) ?? restoredValue(deviceDefault) ?? .full
    }

    private static func restoredValue(_ value: String) -> Self? {
        switch value {
        case "rail": .full
        case "hiddenRail": .hidden
        default: Self(rawValue: value)
        }
    }

    public func visibilityChange(to visible: Bool) -> Self? {
        guard visible != isVisible else { return nil }
        return visible ? .full : .hidden
    }

    public var isVisible: Bool { self == .full }

    public func effective(timerPresented: Bool, inspectorNeedsSpace: Bool) -> Self {
        timerPresented || inspectorNeedsSpace ? .hidden : self
    }
}

public enum MacSidebarDestination: Hashable, Sendable {
    case schedule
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
