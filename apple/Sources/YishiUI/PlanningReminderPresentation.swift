import Foundation

struct PlanningReminderPresentation {
    var pendingReveal: TaskReminderReveal?
    private(set) var highlightedTaskIDs: Set<UUID> = []

    mutating func takeReveal() -> TaskReminderReveal? {
        guard let pendingReveal else { return nil }
        self.pendingReveal = nil
        highlightedTaskIDs = Set(pendingReveal.taskIDs)
        return pendingReveal
    }

    mutating func dismissHighlights() {
        highlightedTaskIDs.removeAll()
    }
}
