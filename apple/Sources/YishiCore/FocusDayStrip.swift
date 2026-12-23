import Foundation

/// The Schedule page's focus blocks for one day, laid out along a horizontal strip.
///
/// Positions are fractions of the strip's width. The strip covers 6:00 to 24:00 and starts earlier
/// when the day has an earlier session.
public struct FocusDayStrip: Equatable, Sendable {
    public struct Block: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let start: Double
        public let end: Double
        public let overrunStart: Double?
        public let isRunning: Bool
    }

    public struct Tick: Identifiable, Equatable, Sendable {
        public let hour: Int
        public let position: Double
        public var id: Int { hour }
    }

    public let blocks: [Block]
    public let ticks: [Tick]
    /// `nil` when the current time is outside the strip.
    public let now: Double?

    private static let firstHour = 6

    public init?(day: ScheduleDay, now: Date, calendar: Calendar) {
        guard let bounds = day.interval,
              let morning = calendar.date(bySettingHour: Self.firstHour, minute: 0, second: 0, of: bounds.start)
        else { return nil }
        let start: Date = if let earliest = day.focus.first?.interval.start, earliest < morning {
            calendar.dateInterval(of: .hour, for: earliest)?.start ?? bounds.start
        } else {
            morning
        }
        let range = DateInterval(start: start, end: bounds.end)
        func position(_ date: Date) -> Double {
            min(1, max(0, date.timeIntervalSince(range.start) / range.duration))
        }

        blocks = day.focus.map { focus in
            Block(
                id: focus.id, start: position(focus.interval.start), end: position(focus.interval.end),
                overrunStart: focus.overrunStart.flatMap { $0 < focus.interval.end ? position($0) : nil },
                isRunning: focus.status == .running || focus.status == .paused
            )
        }
        self.now = range.contains(now) ? position(now) : nil

        let startHour = calendar.component(.hour, from: range.start)
        // In the small widget, labels closer than three hours read as one number.
        let hours = [startHour] + [Self.firstHour, 12, 18].filter { $0 >= startHour + 3 }
        ticks = hours.compactMap { hour in
            let date = hour == startHour
                ? range.start : calendar.date(bySettingHour: hour, minute: 0, second: 0, of: bounds.start)
            return date.map { Tick(hour: hour, position: position($0)) }
        } + [Tick(hour: 24, position: 1)]
    }
}
