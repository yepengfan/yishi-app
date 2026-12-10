import Foundation

/// High-level provider classification inferred from system or external calendar accounts.
public enum CalendarSourceKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case apple
    case google
    case other
}

/// Free/busy scheduling availability of a calendar event.
public enum CalendarAvailability: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case busy
    case free
    case tentative
}

/// Current user's RSVP / participation status for a calendar event.
public enum CalendarParticipationStatus: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case accepted
    case tentative
    case pending
    case declined
    case unknown
}

/// Platform-agnostic authorization state for reading system calendars.
public enum CalendarAuthorizationState: String, Codable, Sendable, Equatable, Hashable {
    case notDetermined
    case fullAccess
    case writeOnly
    case denied
    case restricted
}

/// Descriptor representing a single selectable calendar inside an account (e.g., Google Work or iCloud Personal).
public struct CalendarDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let accountName: String
    public let sourceKind: CalendarSourceKind

    public init(
        id: String,
        title: String,
        accountName: String,
        sourceKind: CalendarSourceKind
    ) {
        self.id = id
        self.title = title
        self.accountName = accountName
        self.sourceKind = sourceKind
    }
}

/// Canonical, platform-agnostic calendar event used for focus conflict detection and timeline display.
public struct CalendarEvent: Identifiable, Codable, Sendable, Equatable, Hashable {
    /// The source may reuse its event identifier for every occurrence of a recurring series.
    public struct OccurrenceID: Hashable, Sendable {
        let calendarID: String
        let eventID: String
        let startDate: Date
    }

    public var occurrenceID: OccurrenceID {
        OccurrenceID(calendarID: calendarID, eventID: id, startDate: startDate)
    }

    public let id: String
    public let externalUID: String?
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let availability: CalendarAvailability
    public let participationStatus: CalendarParticipationStatus
    public let calendarID: String
    public let calendarTitle: String
    public let accountName: String
    public let sourceKind: CalendarSourceKind

    public init(
        id: String,
        externalUID: String? = nil,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        availability: CalendarAvailability = .busy,
        participationStatus: CalendarParticipationStatus = .accepted,
        calendarID: String,
        calendarTitle: String,
        accountName: String,
        sourceKind: CalendarSourceKind
    ) {
        self.id = id
        self.externalUID = externalUID
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.availability = availability
        self.participationStatus = participationStatus
        self.calendarID = calendarID
        self.calendarTitle = calendarTitle
        self.accountName = accountName
        self.sourceKind = sourceKind
    }
}

/// A contiguous free interval available for focused work.
public struct FreeFocusSlot: Identifiable, Sendable, Equatable {
    public let id: String
    public let startDate: Date
    public let endDate: Date
    public let durationMinutes: Int

    public init(startDate: Date, endDate: Date) {
        self.startDate = startDate
        self.endDate = endDate
        let seconds = max(0, endDate.timeIntervalSince(startDate))
        self.durationMinutes = Int(floor(seconds / 60.0))
        self.id = "free-\(Int(startDate.timeIntervalSinceReferenceDate))-\(Int(endDate.timeIntervalSinceReferenceDate))"
    }
}

/// Evaluation of a candidate Pomodoro window placed on the day timeline.
public enum LoupeWindowEvaluation: Sendable, Equatable {
    case free(bufferMinutesAfter: Int?, nextEventStart: Date?)
    case conflict(eventTitle: String, accountLabel: String?, overlapMinutes: Int)
    case past(matchedSession: FocusSession?, matchedEventTitle: String?)
}

/// A busy calendar interval projected onto the 0...60 minute Braun dial coordinate space.
public struct DialMeetingArc: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let startMinute: Double
    public let endMinute: Double
    public let overlapStartMinute: Double?
    public let overlapEndMinute: Double?

    public init(
        id: String,
        title: String,
        startMinute: Double,
        endMinute: Double,
        overlapStartMinute: Double? = nil,
        overlapEndMinute: Double? = nil
    ) {
        self.id = id
        self.title = title
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.overlapStartMinute = overlapStartMinute
        self.overlapEndMinute = overlapEndMinute
    }

    public var hasOverlap: Bool {
        if let overlapStartMinute, let overlapEndMinute {
            return overlapEndMinute > overlapStartMinute
        }
        return false
    }
}

/// Complete 60-minute Braun dial meeting boundary projection for a candidate focus duration.
public struct DialMeetingBoundarySnapshot: Sendable, Equatable {
    public let horizonMinutes: Double
    public let selectedMinutes: Double
    public let meetingArcs: [DialMeetingArc]
    public let nearestBoundaryMinute: Int?
    public let nearestMeetingTitle: String?
    public let collidingMeetingTitle: String?
    public let overlapMinutes: Int
    public let bufferMinutesBeforeMeeting: Int?

    public init(
        horizonMinutes: Double = 60.0,
        selectedMinutes: Double,
        meetingArcs: [DialMeetingArc],
        nearestBoundaryMinute: Int?,
        nearestMeetingTitle: String?,
        collidingMeetingTitle: String?,
        overlapMinutes: Int,
        bufferMinutesBeforeMeeting: Int?
    ) {
        self.horizonMinutes = horizonMinutes
        self.selectedMinutes = selectedMinutes
        self.meetingArcs = meetingArcs
        self.nearestBoundaryMinute = nearestBoundaryMinute
        self.nearestMeetingTitle = nearestMeetingTitle
        self.collidingMeetingTitle = collidingMeetingTitle
        self.overlapMinutes = max(0, overlapMinutes)
        self.bufferMinutesBeforeMeeting = bufferMinutesBeforeMeeting
    }

    public var isColliding: Bool {
        overlapMinutes > 0
    }

    public var isAlignedToBoundary: Bool {
        !isColliding && bufferMinutesBeforeMeeting == 0
    }
}

/// Result of applying gentle magnetic boundary snapping to a dragged dial minute angle.
public struct DialSnapResult: Sendable, Equatable {
    public let minutes: Int
    public let snappedToBoundary: Bool

    public init(minutes: Int, snappedToBoundary: Bool) {
        self.minutes = minutes
        self.snappedToBoundary = snappedToBoundary
    }
}

/// Abstraction for fetching calendars and events from any backing source (EventKit, Google, Debug seed).
public protocol CalendarSourceProvider: Sendable {
    var authorizationState: CalendarAuthorizationState { get }
    func requestAccess() async -> CalendarAuthorizationState
    func fetchCalendars() async -> [CalendarDescriptor]
    func fetchEvents(in range: ClosedRange<Date>) async -> [CalendarEvent]
}

/// Merges and deduplicates calendars and events across one or more `CalendarSourceProvider` instances.
public struct CompositeCalendarAggregator: Sendable {
    private let providers: [any CalendarSourceProvider]

    public init(providers: [any CalendarSourceProvider]) {
        self.providers = providers
    }

    public func fetchCalendars() async -> [CalendarDescriptor] {
        var collected: [CalendarDescriptor] = []
        for provider in providers {
            let items = await provider.fetchCalendars()
            collected.append(contentsOf: items)
        }
        return Self.mergeCalendars(collected)
    }

    public func fetchEvents(in range: ClosedRange<Date>) async -> [CalendarEvent] {
        var collected: [CalendarEvent] = []
        for provider in providers {
            let items = await provider.fetchEvents(in: range)
            collected.append(contentsOf: items)
        }
        return Self.mergeEvents(collected)
    }

    public static func mergeCalendars(_ calendars: [CalendarDescriptor]) -> [CalendarDescriptor] {
        var seenIDs: Set<String> = []
        var unique: [CalendarDescriptor] = []
        unique.reserveCapacity(calendars.count)

        for calendar in calendars where seenIDs.insert(calendar.id).inserted {
            unique.append(calendar)
        }
        return unique
    }

    /// Deduplicates identical events using `externalUID` (`iCalUID`) when present,
    /// falling back to `(normalizedTitle, startDate, endDate)`.
    public static func mergeEvents(_ events: [CalendarEvent]) -> [CalendarEvent] {
        var seenKeys: Set<DeduplicationKey> = []
        var unique: [CalendarEvent] = []
        unique.reserveCapacity(events.count)

        for event in events {
            let key = deduplicationKey(for: event)
            if seenKeys.insert(key).inserted {
                unique.append(event)
            }
        }
        return unique
    }

    private enum DeduplicationKey: Hashable {
        case externalUID(String, startSecond: Int)
        case fallback(normalizedTitle: String, startSecond: Int, endSecond: Int)
    }

    private static func deduplicationKey(for event: CalendarEvent) -> DeduplicationKey {
        let startSecond = Int(event.startDate.timeIntervalSinceReferenceDate.rounded())
        if let rawUID = event.externalUID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawUID.isEmpty {
            return .externalUID(rawUID, startSecond: startSecond)
        }
        let normalizedTitle = event.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let endSecond = Int(event.endDate.timeIntervalSinceReferenceDate.rounded())
        return .fallback(normalizedTitle: normalizedTitle, startSecond: startSecond, endSecond: endSecond)
    }
}
