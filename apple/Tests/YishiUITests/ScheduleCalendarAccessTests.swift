import Foundation
import Synchronization
import Testing
@testable import YishiCore
@testable import YishiUI

@MainActor
struct ScheduleCalendarAccessTests {
    private final class DeniedProvider: CalendarSourceProvider {
        let requests = Mutex(0)
        let authorizationState: CalendarAuthorizationState = .notDetermined

        func requestAccess() async -> CalendarAuthorizationState {
            requests.withLock { $0 += 1 }
            return .denied
        }

        func fetchCalendars() async -> [CalendarDescriptor] { [] }
        func fetchEvents(in range: ClosedRange<Date>) async -> [CalendarEvent] {
            Issue.record("Read a calendar without access.")
            return []
        }
    }

    /// Schedule and the replay load through this one call.
    @Test func loadingADayNeverAsksForAccess() async {
        let provider = DeniedProvider()
        let state = ScheduleScreenState(calendarController: CalendarTimelineController(providers: [provider]))
        let day = DateInterval(start: Date(timeIntervalSince1970: 0), duration: 86_400)
        await state.load(day)
        #expect(state.loadedDays?.includes(day) == true)
        #expect(state.loadedDays?.events.isEmpty == true)
        #expect(provider.requests.withLock { $0 } == 0)
    }
}
