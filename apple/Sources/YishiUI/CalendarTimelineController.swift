import EventKit
import Foundation
import Observation
import YishiCore

/// Observable controller bridging `CalendarSourceProvider` (EventKit or DEBUG demo seed) into SwiftUI.
/// Avoids high-frequency polling: refreshes on appear, day rollover, explicit user grant, and `.EKEventStoreChanged`.
@MainActor
@Observable
public final class CalendarTimelineController {
    public private(set) var authorizationState: CalendarAuthorizationState
    public private(set) var calendars: [CalendarDescriptor]
    public private(set) var events: [CalendarEvent]
    public private(set) var isLoading: Bool
    public let isDemoMode: Bool

    private let primaryProvider: any CalendarSourceProvider
    private let aggregator: CompositeCalendarAggregator
    private var lastLoadedDayStart: Date?

    public init(
        providers: [any CalendarSourceProvider]? = nil,
        isDemoMode: Bool = false
    ) {
        let resolvedProviders = providers ?? [EventKitCalendarProvider()]
        let firstProvider = resolvedProviders.first ?? EventKitCalendarProvider()
        self.primaryProvider = firstProvider
        self.aggregator = CompositeCalendarAggregator(providers: resolvedProviders)
        self.authorizationState = firstProvider.authorizationState
        self.calendars = []
        self.events = []
        self.isLoading = false
        self.isDemoMode = isDemoMode
        self.lastLoadedDayStart = nil
    }

    /// Requests system calendar read access and refreshes calendars & day events immediately on grant.
    public func requestAccess(for referenceDate: Date = Date()) async {
        authorizationState = await primaryProvider.requestAccess()
        await refresh(for: referenceDate)
    }

    var scheduleAuthorization: CalendarAuthorizationState { primaryProvider.authorizationState }

    func loadScheduleEvents(in interval: DateInterval) async -> [CalendarEvent] {
        guard scheduleAuthorization == .fullAccess else { return [] }
        return await aggregator.fetchEvents(in: interval.start...interval.end)
    }

    #if os(iOS)
    func scheduleOccurrence(_ event: CalendarEvent) -> EKEvent? {
        (primaryProvider as? EventKitCalendarProvider)?.resolveOccurrence(event)
    }
    #endif

    /// Refreshes calendars and day events for the local day containing `referenceDate`.
    public func refresh(for referenceDate: Date = Date(), calendar: Calendar = .current) async {
        authorizationState = primaryProvider.authorizationState
        guard authorizationState == .fullAccess else {
            calendars = []
            events = []
            lastLoadedDayStart = nil
            return
        }

        isLoading = true
        defer { isLoading = false }

        let dayStart = calendar.startOfDay(for: referenceDate)
        let fetchLower = dayStart.addingTimeInterval(-6 * 3600)
        let fetchUpper = dayStart.addingTimeInterval(30 * 3600)

        async let fetchedCalendars = aggregator.fetchCalendars()
        async let fetchedEvents = aggregator.fetchEvents(in: fetchLower...fetchUpper)

        calendars = await fetchedCalendars
        events = await fetchedEvents
        lastLoadedDayStart = dayStart
    }

    /// Refreshes only when the local calendar day has changed (or before initial load).
    public func refreshIfNeeded(for referenceDate: Date = Date(), calendar: Calendar = .current) async {
        let dayStart = calendar.startOfDay(for: referenceDate)
        if lastLoadedDayStart != dayStart || authorizationState != primaryProvider.authorizationState {
            await refresh(for: referenceDate, calendar: calendar)
        }
    }

    /// Observes EventKit store mutations cleanly for the lifetime of the SwiftUI `.task` modifier.
    public func observeSystemStoreChanges() async {
        guard !isDemoMode else { return }
        for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
            await refresh(for: Date())
        }
    }

    /// Groups loaded calendars by account name in a stable presentation order for the Calendar Filter Sheet.
    public var groupedCalendars: [(accountName: String, calendars: [CalendarDescriptor])] {
        let grouped = Dictionary(grouping: calendars, by: \.accountName)
        return grouped.keys
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .map { key in
                let sortedItems = (grouped[key] ?? []).sorted {
                    $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                }
                return (accountName: key, calendars: sortedItems)
            }
    }
}
