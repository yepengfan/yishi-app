import Foundation
import Testing
@testable import YishiUI

@MainActor
struct BreakOverNotificationTests {
    @Test(arguments: [("en", "Break over"), ("zh-Hans", "休息结束")])
    func breakAlertContainsOnlyTheTimerTitleAndTaskName(language: String, expectedTitle: String) throws {
        let url = try #require(Bundle.module.url(forResource: language, withExtension: "lproj"))
        let bundle = try #require(Bundle(url: url))
        let content = TaskReminderCoordinator.breakOverContent(
            sessionID: UUID(), taskTitle: "Plan", bundle: bundle
        )
        #expect(content.title == expectedTitle)
        #expect(content.body == "Plan")
    }
}
