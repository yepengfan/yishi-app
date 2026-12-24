import Foundation
import Testing
import YishiCore
@testable import YishiSync

@MainActor
struct FocusSettingsSyncTests {
    @Test func localEditsSurviveRelaunchAndStayWithinTheirNamespace() throws {
        let suite = "FocusSettingsSyncTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let engine = PomodoroEngine(store: InMemoryFocusStore())
        let preferences = FocusSettingsSync(namespace: "development", defaults: defaults)
        preferences.attach(to: engine)
        let chosen = FocusSettings(focusMinutes: 33, breakMinutes: 7, endBehavior: .keepCounting, timerAlertsEnabled: false,
                                   sleep: SleepSchedule(bedtime: 75, wakeTime: 560))
        engine.settings = chosen

        let relaunched = PomodoroEngine(store: InMemoryFocusStore())
        let reloaded = FocusSettingsSync(namespace: "development", defaults: defaults)
        reloaded.attach(to: relaunched)
        #expect(relaunched.settings == chosen)

        let release = PomodoroEngine(store: InMemoryFocusStore())
        let releasePreferences = FocusSettingsSync(namespace: "production", defaults: defaults)
        releasePreferences.attach(to: release)
        #expect(release.settings == FocusSettings())
    }
}
