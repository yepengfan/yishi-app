import Foundation
import Testing
@testable import YishiUI

struct PlanningReminderPresentationTests {
    @Test func scrollsOnceAndKeepsTheHighlightVisible() {
        let tasks = [UUID(), UUID(), UUID()]
        let reveal = TaskReminderReveal(taskIDs: tasks)
        var presentation = PlanningReminderPresentation(pendingReveal: reveal)

        #expect(presentation.takeReveal()?.taskIDs == tasks)
        #expect(presentation.highlightedTaskIDs == Set(tasks))
        #expect(presentation.takeReveal() == nil)
    }

    @Test func dismissalDoesNotReplayTheRevealWhenTasksReappears() {
        let reveal = TaskReminderReveal(taskIDs: [UUID(), UUID()])
        var presentation = PlanningReminderPresentation(pendingReveal: reveal)
        _ = presentation.takeReveal()

        presentation.dismissHighlights()

        #expect(presentation.highlightedTaskIDs.isEmpty)
        #expect(presentation.takeReveal() == nil)
    }

    @Test func anotherNotificationReplacesTheHighlightAndScrollsInPriorityOrder() {
        let original = TaskReminderReveal(taskIDs: [UUID(), UUID()])
        let next = TaskReminderReveal(taskIDs: [UUID(), original.taskIDs[0]])
        var presentation = PlanningReminderPresentation(pendingReveal: original)
        _ = presentation.takeReveal()

        presentation.pendingReveal = next

        #expect(presentation.takeReveal()?.taskIDs == next.taskIDs)
        #expect(presentation.highlightedTaskIDs == Set(next.taskIDs))
        #expect(presentation.takeReveal() == nil)
    }
}
