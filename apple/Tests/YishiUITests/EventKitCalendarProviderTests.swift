import EventKit
import Testing
@testable import YishiUI

@Suite("EventKit calendar filtering")
struct EventKitCalendarProviderTests {
    @Test("Retains events unless EventKit reports them canceled")
    func importsEventsByStatus() {
        #expect(EventKitCalendarProvider.shouldImport(status: .none))
        #expect(EventKitCalendarProvider.shouldImport(status: .confirmed))
        #expect(EventKitCalendarProvider.shouldImport(status: .tentative))
        #expect(!EventKitCalendarProvider.shouldImport(status: .canceled))
    }
}
