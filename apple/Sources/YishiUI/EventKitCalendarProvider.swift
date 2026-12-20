import CoreGraphics
import EventKit
import Foundation
import YishiCore

/// Native Apple EventKit provider reading all system calendars (Apple iCloud, synced Google, Exchange, CalDAV)
/// offline on iOS/iPadOS 27+ and macOS 26+.
public final class EventKitCalendarProvider: CalendarSourceProvider, @unchecked Sendable {
    private let store: EKEventStore
    private let lock = NSLock()

    public init(store: EKEventStore = EKEventStore()) {
        self.store = store
    }

    public var authorizationState: CalendarAuthorizationState {
        Self.mapAuthorizationStatus(EKEventStore.authorizationStatus(for: .event))
    }

    public func requestAccess() async -> CalendarAuthorizationState {
        let current = authorizationState
        if current == .fullAccess || current == .denied || current == .restricted {
            return current
        }

        do {
            _ = try await store.requestFullAccessToEvents()
        } catch {
            return authorizationState
        }

        return authorizationState
    }

    public func fetchCalendars() async -> [CalendarDescriptor] {
        guard authorizationState == .fullAccess else { return [] }
        return lock.withLock {
            store.calendars(for: .event)
                .map { calendar in
                    let accountName = Self.resolvedAccountName(for: calendar)
                    let sourceKind = Self.inferSourceKind(
                        sourceTitle: calendar.source.title,
                        calendarTitle: calendar.title,
                        sourceType: calendar.source.sourceType
                    )
                    return CalendarDescriptor(
                        id: calendar.calendarIdentifier,
                        title: calendar.title,
                        accountName: accountName,
                        sourceKind: sourceKind
                    )
                }
                .sorted { lhs, rhs in
                    if lhs.accountName != rhs.accountName {
                        return lhs.accountName.localizedCaseInsensitiveCompare(rhs.accountName) == .orderedAscending
                    }
                    return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
                }
        }
    }

    public func fetchEvents(in range: ClosedRange<Date>) async -> [CalendarEvent] {
        guard authorizationState == .fullAccess, range.upperBound > range.lowerBound else {
            return []
        }

        return lock.withLock {
            let predicate = store.predicateForEvents(
                withStart: range.lowerBound,
                end: range.upperBound,
                calendars: nil
            )
            return store.events(matching: predicate).compactMap { event in
                guard Self.shouldImport(status: event.status) else { return nil }
                return Self.mapEvent(event)
            }
        }
    }

    public func fetchDetails(for event: CalendarEvent) async -> CalendarEventDetails? {
        guard authorizationState == .fullAccess, event.startDate < event.endDate else { return nil }
        return lock.withLock {
            let predicate = store.predicateForEvents(
                withStart: event.startDate, end: event.endDate, calendars: nil
            )
            let occurrence = store.events(matching: predicate).first {
                $0.calendar?.calendarIdentifier == event.calendarID &&
                    $0.eventIdentifier == event.id && $0.startDate == event.startDate
            }
            return occurrence.map(Self.details(from:))
        }
    }

    static func shouldImport(status: EKEventStatus) -> Bool {
        status != .canceled
    }

    static func mapAuthorizationStatus(_ status: EKAuthorizationStatus) -> CalendarAuthorizationState {
        switch status {
        case .notDetermined:
            return .notDetermined
        case .fullAccess:
            return .fullAccess
        case .writeOnly:
            return .writeOnly
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .denied
        }
    }

    static func inferSourceKind(
        sourceTitle: String,
        calendarTitle: String,
        sourceType: EKSourceType
    ) -> CalendarSourceKind {
        let combined = "\(sourceTitle) \(calendarTitle)".lowercased()
        if combined.contains("google") || combined.contains("gmail") {
            return .google
        }
        if sourceType == .local ||
            sourceType == .birthdays ||
            combined.contains("icloud") ||
            combined.contains("apple") ||
            sourceType == .calDAV {
            return .apple
        }
        return .other
    }

    private static func resolvedAccountName(for calendar: EKCalendar) -> String {
        let sourceTitle = calendar.source.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sourceTitle.isEmpty {
            return sourceTitle
        }
        switch calendar.source.sourceType {
        case .local:
            return String(localized: "Local Calendar", bundle: .module)
        case .birthdays:
            return String(localized: "Apple", bundle: .module)
        case .subscribed:
            return String(localized: "Subscribed Calendar", bundle: .module)
        default:
            return String(localized: "System Calendar", bundle: .module)
        }
    }

    private static func mapEvent(_ event: EKEvent) -> CalendarEvent? {
        guard let startDate = event.startDate,
              let endDate = event.endDate,
              let calendar = event.calendar else {
            return nil
        }

        let trimmedTitle = (event.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmedTitle.isEmpty ? String(localized: "Event", bundle: .module) : trimmedTitle
        let fallbackID = "\(calendar.calendarIdentifier)-\(Int(startDate.timeIntervalSinceReferenceDate))"
        let eventID = event.eventIdentifier ?? fallbackID
        let accountName = resolvedAccountName(for: calendar)
        let sourceKind = inferSourceKind(
            sourceTitle: calendar.source.title,
            calendarTitle: calendar.title,
            sourceType: calendar.source.sourceType
        )

        return CalendarEvent(
            id: eventID,
            externalUID: event.calendarItemExternalIdentifier,
            title: title,
            startDate: startDate,
            endDate: endDate,
            isAllDay: event.isAllDay,
            availability: mapAvailability(event.availability),
            participationStatus: mapParticipationStatus(for: event),
            calendarID: calendar.calendarIdentifier,
            calendarTitle: calendar.title,
            accountName: accountName,
            sourceKind: sourceKind,
            tint: calendarTint(calendar)
        )
    }

    static func details(from event: EKEvent) -> CalendarEventDetails {
        CalendarEventDetails(
            recurrence: recurrence(from: event.recurrenceRules ?? []),
            location: event.location ?? event.structuredLocation?.title,
            notes: event.notes
        )
    }

    private static func recurrence(from rules: [EKRecurrenceRule]) -> CalendarEventRepeat? {
        guard let rule = rules.first else { return nil }
        guard rules.count == 1, rule.daysOfTheMonth?.isEmpty != false, rule.monthsOfTheYear?.isEmpty != false,
              rule.weeksOfTheYear?.isEmpty != false, rule.daysOfTheYear?.isEmpty != false,
              rule.setPositions?.isEmpty != false else { return .custom }
        if let days = rule.daysOfTheWeek, !days.isEmpty {
            guard rule.frequency == .weekly, days.allSatisfy({ $0.weekNumber == 0 }) else { return .custom }
            let calendarWeekdays = TaskRepeatFormatting.calendarWeekdays
            let weekdays = days.compactMap { day in
                let index = day.dayOfTheWeek.rawValue - 1
                return calendarWeekdays.indices.contains(index) ? calendarWeekdays[index] : nil
            }
            guard weekdays.count == days.count else { return .custom }
            return .weekly(interval: rule.interval, weekdays: Set(weekdays))
        }
        let frequency: CalendarEventRepeat.Frequency
        switch rule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        @unknown default: return .custom
        }
        return .interval(frequency, count: rule.interval)
    }

    private static func calendarTint(_ calendar: EKCalendar) -> CalendarTint? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let color = calendar.cgColor?.converted(to: space, intent: .defaultIntent, options: nil),
              let components = color.components, components.count >= 3 else { return nil }
        return CalendarTint(red: components[0], green: components[1], blue: components[2])
    }

    private static func mapAvailability(_ availability: EKEventAvailability) -> CalendarAvailability {
        switch availability {
        case .free:
            return .free
        case .tentative:
            return .tentative
        case .busy, .unavailable, .notSupported:
            return .busy
        @unknown default:
            return .busy
        }
    }

    private static func mapParticipationStatus(for event: EKEvent) -> CalendarParticipationStatus {
        guard let selfAttendee = event.attendees?.first(where: \.isCurrentUser) else {
            return .accepted
        }
        switch selfAttendee.participantStatus {
        case .accepted:
            return .accepted
        case .tentative:
            return .tentative
        case .pending:
            return .pending
        case .declined:
            return .declined
        case .unknown, .delegated, .completed, .inProcess:
            return .unknown
        @unknown default:
            return .unknown
        }
    }
}
