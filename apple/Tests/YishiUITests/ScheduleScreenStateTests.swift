import Foundation
import Observation
import Synchronization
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

    @Test
    func choosingScheduleWhileItIsShowingReturnsToTodayAroundNow() {
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let calendar = Calendar(identifier: .gregorian)
        let state = ScheduleScreenState(calendarController: nil)
        state.daySelection.step(1, now: now, calendar: calendar)
        state.highlightedTask = UUID()
        let requests = state.daySelection.nowRequests

        state.chooseSchedule(whileShowing: true)
        #expect(state.daySelection.isToday(at: now, calendar: calendar))
        #expect(state.daySelection.nowRequests == requests + 1)
        #expect(state.highlightedTask == nil)

        // On today it still asks for the hours around now, so a timeline scrolled away comes back.
        state.chooseSchedule(whileShowing: true)
        #expect(state.daySelection.nowRequests == requests + 2)
    }

    @Test
    func openingScheduleFromAnotherPageKeepsTheDayAndHours() {
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let calendar = Calendar(identifier: .gregorian)
        let state = ScheduleScreenState(calendarController: nil)
        state.daySelection.step(1, now: now, calendar: calendar)
        let shown = state.daySelection.day(at: now, calendar: calendar)
        let requests = state.daySelection.nowRequests

        state.chooseSchedule(whileShowing: false)
        #expect(state.daySelection.day(at: now, calendar: calendar) == shown)
        #expect(state.daySelection.nowRequests == requests)
    }

    @Test
    func savingTheTimelineOffsetDoesNotRedrawThePage() {
        let state = ScheduleScreenState(calendarController: nil)
        let changed = Mutex(false)
        withObservationTracking {
            _ = state.timelinePosition
        } onChange: {
            changed.withLock { $0 = true }
        }

        state.timelinePosition = ScheduleTimelinePosition(nowRequest: 0, offset: 480)
        #expect(!changed.withLock { $0 })
        #expect(state.timelinePosition?.offset == 480)
    }

    @Test
    func aScheduleLinkClosesAReplay() {
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let calendar = Calendar(identifier: .gregorian)
        let state = ScheduleScreenState(calendarController: nil)
        state.daySelection.step(-1, now: now, calendar: calendar)
        let yesterday = calendar.dateInterval(of: .day, for: now.addingTimeInterval(-86_400))
        state.replayedDay = yesterday.map { ReplayedDay(interval: $0, calendar: calendar) }
        #expect(state.replayedDay != nil)

        state.showToday()
        #expect(state.replayedDay == nil)
        #expect(state.daySelection.isToday(at: now, calendar: calendar))
    }

    @Test
    func choosingScheduleAgainClosesAReplayAndShowsTodayAroundNow() {
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let calendar = Calendar(identifier: .gregorian)
        let state = ScheduleScreenState(calendarController: nil)
        state.daySelection.step(-1, now: now, calendar: calendar)
        let yesterday = calendar.dateInterval(of: .day, for: now.addingTimeInterval(-86_400))
        state.replayedDay = yesterday.map { ReplayedDay(interval: $0, calendar: calendar) }
        let requests = state.daySelection.nowRequests

        state.chooseSchedule(whileShowing: true)
        #expect(state.replayedDay == nil)
        #expect(state.daySelection.isToday(at: now, calendar: calendar))
        #expect(state.daySelection.nowRequests == requests + 1)
    }
}
