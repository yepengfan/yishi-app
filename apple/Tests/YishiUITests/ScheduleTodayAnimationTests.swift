import Testing
@testable import YishiUI

@MainActor
struct ScheduleTodayAnimationTests {
    @Test
    func onlyVisibilityChangesAnimateWithMotionEnabled() {
        #expect(ScheduleScreenState.todayButtonAnimation(from: true, to: false, reduceMotion: false) != nil)
        #expect(ScheduleScreenState.todayButtonAnimation(from: false, to: true, reduceMotion: false) != nil)
        #expect(ScheduleScreenState.todayButtonAnimation(from: false, to: false, reduceMotion: false) == nil)
        #expect(ScheduleScreenState.todayButtonAnimation(from: true, to: true, reduceMotion: false) == nil)
        #expect(ScheduleScreenState.todayButtonAnimation(from: true, to: false, reduceMotion: true) == nil)
        #expect(ScheduleScreenState.todayButtonAnimation(from: false, to: true, reduceMotion: true) == nil)
    }
}
