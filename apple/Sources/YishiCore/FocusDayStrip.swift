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

extension FocusDayStrip {
    /// The strip at its real size, in points along its length. The Lock Screen circle bends the same line into a ring.
    public struct Drawing: Equatable, Sendable {
        public struct Segment: Identifiable, Equatable, Sendable {
            public let id: UUID
            public let start: Double
            public let length: Double
            /// The part before overtime. Equal to `length` without overtime.
            public let regularLength: Double
            public let isRunning: Bool
            public var end: Double { start + length }
        }

        public struct Now: Equatable, Sendable {
            public let start: Double
            /// The running block's outline already ends here. A paused block stays behind while now moves on.
            public let endsRunningBlock: Bool
        }

        public static let nowLength = 1.5
        // A 25-minute block is about 3 points long on the short sides, so an outline needs a floor to stay open.
        private static let runningMinimum = 4.5
        private static let minimum = 1.0
        private static let gap = 0.5

        public let segments: [Segment]
        public let now: Now?

        fileprivate init(strip: FocusDayStrip, length: Double) {
            segments = strip.blocks.map { block in
                let segment = max(
                    block.isRunning ? Self.runningMinimum : Self.minimum, (block.end - block.start) * length - Self.gap
                )
                let regular = block.overrunStart.map { ($0 - block.start) / (block.end - block.start) } ?? 1
                return Segment(
                    id: block.id, start: max(0, min(block.start * length, length - segment)), length: segment,
                    regularLength: segment * regular, isRunning: block.isRunning
                )
            }
            let runningEnd = segments.last(where: \.isRunning)?.end ?? 0
            now = strip.now.map { position in
                let center = max(0, position * length - Self.nowLength / 2)
                return Now(
                    start: max(0, min(length - Self.nowLength, max(center, runningEnd))),
                    endsRunningBlock: runningEnd > 0 && runningEnd >= center
                )
            }
        }
    }

    public func drawing(length: Double) -> Drawing {
        Drawing(strip: self, length: length)
    }
}
