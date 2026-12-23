import Foundation
import Testing
@testable import YishiUI

@MainActor
struct ScheduleScreenStateTests {
    @Test
    func aScheduleLinkReturnsToTodayAndClearsTheSelection() {
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let calendar = Calendar(identifier: .gregorian)
        let state = ScheduleScreenState(calendarController: nil)
        state.daySelection.step(3, now: now, calendar: calendar)
        state.highlightedTask = UUID()
        #expect(!state.daySelection.isToday(at: now, calendar: calendar))

        state.showToday()
        #expect(state.daySelection.isToday(at: now, calendar: calendar))
        #expect(state.highlightedTask == nil)
        #expect(state.detail == nil)
    }
}
