import Foundation
import Testing
import UserNotifications
import YishiCore
@testable import YishiUI

struct TimerAlertNotificationTests {
    @MainActor
    @Test func automaticFocusAndBreakHaveIndependentPendingRequests() throws {
        let start = Date(timeIntervalSinceReferenceDate: 600)
        let clock = ManualFocusClock(initialDate: start)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore(),
                                    settings: FocusSettings(focusMinutes: 2, breakMinutes: 1, endBehavior: .automaticBreak))
        let task = try #require(engine.addTask(title: "Write outline"))
        engine.openTimer(for: .task(task.id))
        engine.startFocus()

        let scheduled = engine.timerAlertChanges(pending: [:])
        #expect(scheduled.requiredSlots == 2)
        #expect(Set(scheduled.schedule.map(\.id)).count == 2)
        #expect(scheduled.schedule.map(\.fireDate) == [start.addingTimeInterval(120), start.addingTimeInterval(180)])
        let pending = Dictionary(uniqueKeysWithValues: scheduled.schedule.map { ($0.id, $0) })
        clock.advance(by: 120)
        engine.tick()
        let atFocusDeadline = engine.timerAlertChanges(pending: pending)
        #expect(atFocusDeadline.schedule.isEmpty)
        #expect(atFocusDeadline.cancel.isEmpty)
    }

    @Test func keepsOnlyTheNewestDeliveredTimerAlert() {
        let oldFocus = delivery("focus", category: .focusEnd, second: 10)
        let newBreak = delivery("break", category: .breakEnd, second: 20)
        let reminder = delivery("reminder", category: nil, second: 30)
        #expect(TimerAlertDelivery.changes(from: [reminder, newBreak, oldFocus]).remove == ["focus"])
        let replacement = TimerAlertDelivery.changes(from: [reminder, oldFocus], presenting: newBreak)
        #expect(replacement.remove == ["focus"])
        #expect(replacement.shouldPresent)
        #expect(!TimerAlertDelivery.changes(from: [newBreak], presenting: oldFocus).shouldPresent)

        let lateFocus = TimerAlertDelivery(identifier: oldFocus.identifier, categoryIdentifier: oldFocus.categoryIdentifier,
                                           deliveredAt: Date(timeIntervalSinceReferenceDate: 40), fireDate: oldFocus.fireDate)
        #expect(!TimerAlertDelivery.changes(from: [newBreak], presenting: lateFocus).shouldPresent)
    }

    @Test func acknowledgmentClearsLegacyAndCurrentTimerAlertsWithoutTouchingReminders() {
        let legacy = (0..<68).map { index in
            TimerAlertDelivery(identifier: "legacy-\(index)", categoryIdentifier: TimerAlertRequest.Kind.breakEnd.rawValue,
                               deliveredAt: .distantPast, fireDate: nil)
        }
        let reminder = delivery("example-reminder", category: nil, second: 9)
        let focus = delivery("focus", category: .focusEnd, second: 10)
        let previousClock = TimerAlertDelivery(
            identifier: "previous-clock", categoryIdentifier: TimerAlertRequest.Kind.breakEnd.rawValue,
            deliveredAt: Date(timeIntervalSinceReferenceDate: 5), fireDate: Date(timeIntervalSinceReferenceDate: 500)
        )
        let upcomingBreak = delivery("break", category: .breakEnd, second: 30)
        let changes = TimerAlertDelivery.changes(
            from: legacy + [reminder, focus, previousClock, upcomingBreak],
            firedThrough: Date(timeIntervalSinceReferenceDate: 10), deliveredThrough: Date(timeIntervalSinceReferenceDate: 5)
        )
        #expect(Set(changes.remove) == Set(legacy.map(\.identifier) + ["focus", "previous-clock"]))
    }

    private func delivery(_ id: String, category: TimerAlertRequest.Kind?, second: TimeInterval) -> TimerAlertDelivery {
        let date = Date(timeIntervalSinceReferenceDate: second)
        return TimerAlertDelivery(identifier: id, categoryIdentifier: category?.rawValue ?? "yishi.task-reminder.merged",
                                  deliveredAt: date, fireDate: date)
    }

    @Test(arguments: [TimerAlertRequest.Kind.focusEnd, .breakEnd])
    func timerAlertUsesATimeSensitiveSystemNotification(kind: TimerAlertRequest.Kind) throws {
        let id = UUID()
        let fireDate = Date(timeIntervalSinceReferenceDate: 600)
        let alert = TimerAlertRequest(kind: kind, sessionID: id, taskTitle: "Write outline", fireDate: fireDate)
        let request = TaskReminderCoordinator.notification(for: alert, delay: 60)
        let trigger = try #require(request.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(request.identifier == "\(kind.rawValue).\(id.uuidString)")
        #expect(request.content.categoryIdentifier == kind.rawValue)
        #expect(request.content.body == "Write outline")
        #expect(request.content.sound == .default)
        #expect(request.content.interruptionLevel == .timeSensitive)
        #expect(trigger.timeInterval == 60)
        #expect(!trigger.repeats)
    }

    @Test func taskRemindersStayActiveSystemNotifications() throws {
        let fireDate = Date(timeIntervalSinceReferenceDate: 600)
        let single = TaskReminderRequest(taskID: UUID(), title: "Write outline", fireDate: fireDate)
        let other = TaskReminderRequest(taskID: UUID(), title: "Book flights", fireDate: fireDate)
        let merged = try #require(TaskReminderRequest(members: single.members + other.members))
        for reminder in [single, merged] {
            let content = try TaskReminderCoordinator.notification(for: reminder).content
            #expect(content.interruptionLevel == .active)
        }
    }

    @Test func aPendingNotificationKeepsThePostponedReminder() throws {
        let due = Date(timeIntervalSinceReferenceDate: 3600)
        let task = TaskItem(title: "Write outline", deadline: due, reminder: .atTime)
        let start = due.addingTimeInterval(-60)
        let request = try #require(TaskReminderRequest.desired(for: [task], after: start).first)
        let postponed = try #require(request.postponed(at: due.addingTimeInterval(5), tasks: [task]))
        let notification = try TaskReminderCoordinator.notification(for: postponed)
        let read = try #require(TaskReminderCoordinator.reminderRequest(notification))
        #expect(notification.identifier == request.id)
        #expect(read == postponed)
        let after = due.addingTimeInterval(120)
        #expect(TaskReminderRequest.desired(for: [task], after: after, pending: [read]) == [postponed])
        let trigger = try #require(notification.trigger as? UNCalendarNotificationTrigger)
        #expect(!trigger.repeats)
        #expect(Calendar(identifier: .gregorian).date(from: trigger.dateComponents) == due.addingTimeInterval(605))
    }
}
