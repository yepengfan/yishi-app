import Foundation
import Testing
import UserNotifications
import YishiCore
@testable import YishiUI

struct TimerAlertNotificationTests {
    @Test(arguments: [TimerAlertRequest.Kind.focusEnd, .breakEnd])
    func timerAlertUsesAnActiveSystemNotification(kind: TimerAlertRequest.Kind) throws {
        let id = UUID()
        let fireDate = Date(timeIntervalSinceReferenceDate: 600)
        let alert = TimerAlertRequest(kind: kind, sessionID: id, taskTitle: "Write outline", fireDate: fireDate)
        let request = TaskReminderCoordinator.notification(for: alert, delay: 60)
        let trigger = try #require(request.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(request.identifier == "\(kind.rawValue).\(id.uuidString)")
        #expect(request.content.categoryIdentifier == kind.rawValue)
        #expect(request.content.body == "Write outline")
        #expect(request.content.sound == .default)
        #expect(request.content.interruptionLevel == .active)
        #expect(trigger.timeInterval == 60)
        #expect(!trigger.repeats)
    }
}
