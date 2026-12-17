import EventKit
import Foundation
import Testing
@testable import YishiCore
@testable import YishiUI

struct ScheduleEventDetailTests {
    @Test func readsDetailsFromAnUnsavedFixtureWithoutChangingTheEvent() {
        let event = EKEvent(eventStore: EKEventStore())
        event.location = "  Demo Library  "
        event.notes = "  Bring the reading list.\n"
        event.recurrenceRules = [EKRecurrenceRule(recurrenceWith: .daily, interval: 2, end: nil)]

        let details = EventKitCalendarProvider.details(from: event)
        #expect(details.location == "Demo Library")
        #expect(details.notes == "Bring the reading list.")
        #expect(details.recurrence == .interval(.daily, count: 2))
        #expect(event.location == "  Demo Library  ")
    }

    @Test func omitsBlankOptionalFields() {
        let details = CalendarEventDetails(location: "  ", notes: "\n\t")
        #expect(details.location == nil)
        #expect(details.notes == nil)
        #expect(details.recurrence == nil)
    }

    @Test func opensCalendarUsingSecondsFromTheCalendarReferenceDate() {
        let date = Date(timeIntervalSinceReferenceDate: 43_200)
        #expect(ScheduleEventDetail.calendarURL(for: date)?.absoluteString == "calshow:43200")
    }
}
