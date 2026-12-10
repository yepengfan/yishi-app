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
    case focus
    case planning
    case queueOverview
    case queue(UUID)

    public var queueID: UUID? {
        if case .queue(let id) = self { return id }
        return nil
    }

    public init?(url: URL) {
        guard url.scheme == "yishi" else { return nil }
        switch url.host {
        case "focus": self = .focus
        case "planning", "tasks": self = .planning
        case "queue": self = .queueOverview
        default: return nil
        }
    }
}

public struct SidebarFocusBadge {
    public let text: String
    public let taskTitle: String?
    public var isLive: Bool { taskTitle != nil }

    public func showsCapsule(sidebar: MacSidebarState, isOnFocus: Bool) -> Bool {
        isLive && !sidebar.isVisible && !isOnFocus
    }
}

extension PomodoroEngine {
    public func sidebarFocusBadge(at now: Date? = nil) -> SidebarFocusBadge {
        let reference = now ?? currentDate
        let phase = effectivePhase(at: reference)
        if let activeSession, phase == .focusing || phase == .overrun {
            return SidebarFocusBadge(text: displayTimeText(at: reference), taskTitle: activeSession.taskTitle)
        }
        let text = phase == .paused ? displayTimeText(at: reference) : "\(selectedDurationMinutes)m"
        return SidebarFocusBadge(text: text, taskTitle: nil)
    }

    public var sidebarPlanningBadge: String {
        String(tasks.count(where: \.isOpenForPlanning))
    }
}

extension BudgetedQueueEvaluation {
    public var sidebarBudgetText: String {
        let spent = SidebarBudgetFormat.minutes(cycleSpentMinutes, condensed: true)
        let target = SidebarBudgetFormat.minutes(cycleTargetMinutes, condensed: true)
        return "\(spent)/\(target)"
    }
}

extension WeeklyQueueBudgetSummary {
    public var sidebarBudgetText: String {
        let spent = SidebarBudgetFormat.minutes(totalWeeklySpentMinutes)
        let target = SidebarBudgetFormat.minutes(totalWeeklyTargetMinutes)
        return "\(spent) / \(target)"
    }
}

private enum SidebarBudgetFormat {
    static func minutes(_ minutes: Int, condensed: Bool = false) -> String {
        let hours = minutes / 60
        let remainder = minutes % 60
        if hours == 0 { return "\(remainder)m" }
        if remainder == 0 { return "\(hours)h" }
        return condensed ? "\(hours)h\(remainder)" : "\(hours)h \(remainder)m"
    }
}
