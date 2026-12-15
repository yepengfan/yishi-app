import Foundation
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct BreakOverNotificationTests {
    @Test(arguments: [("en", "Break over"), ("zh-Hans", "休息结束")])
    func breakAlertContainsOnlyTheTimerTitleAndTaskName(language: String, expectedTitle: String) throws {
        let url = try #require(Bundle.module.url(forResource: language, withExtension: "lproj"))
        let bundle = try #require(Bundle(url: url))
        let alert = TimerAlertRequest(kind: .breakEnd, sessionID: UUID(), taskTitle: "Plan", fireDate: .distantFuture)
        let content = TaskReminderCoordinator.notification(for: alert, delay: 60, bundle: bundle).content
        #expect(content.title == expectedTitle)
        #expect(content.body == "Plan")
    }
}
