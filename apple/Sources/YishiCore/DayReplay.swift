import Foundation

/// One ended day as the replay shows it, read from the Schedule page's own day model.
///
/// Times are minutes since the day began, so a daylight saving day keeps its real 23 or 25 hours.
public struct DayReplay: Sendable, Equatable {
    public enum Kind: Sendable, Hashable {
        case focus, overtime, meeting, sleep, rest

        public var isFocus: Bool { self == .focus || self == .overtime }
        public var isAtDesk: Bool { isFocus || self == .meeting }
    }

    /// A stretch of the day with one thing on screen.
    public struct Span: Sendable, Equatable {
        public let kind: Kind
        public let range: Range<Double>
        /// The whole record, which can be longer than the visible part.
        public let record: Range<Double>
        public let title: String?
        public let taskID: UUID?
    }

    public struct Totals: Sendable, Equatable {
        public let focusSeconds: TimeInterval
        public let focusCount: Int
        /// Meeting time without focus on top of it.
        public let meetingSeconds: TimeInterval
        public let sleepSeconds: TimeInterval
    }

    struct Scene: Sendable, Equatable {
        let kind: Kind
        let range: Range<Double>
    }

    /// Between two desk records, a gap shorter than this keeps the person at the desk.
    static let shortGap = 15.0

    public let interval: DateInterval
    public let calendar: Calendar
    /// Covers the day from 0 to `length` without gaps.
    public let spans: [Span]
    public let totals: Totals
    /// When each finished focus session reached its planned length.
    public let finishedFocusTimes: [Double]
    /// Minutes at which the wall clock reads 0, 6, 12, 18 and 24.
    public let ticks: [Double]
    let scenes: [Scene]

    public var length: Double { interval.duration / 60 }

    public init?(day: ScheduleDay, sleep: SleepSchedule, calendar: Calendar) {
        guard let interval = day.interval else { return nil }
        self.interval = interval
        self.calendar = calendar
        func minute(_ date: Date) -> Double {
            min(max(date.timeIntervalSince(interval.start), 0), interval.duration) / 60
        }
        func range(_ part: DateInterval) -> Range<Double> { minute(part.start)..<minute(part.end) }

        // Later entries cover earlier ones.
        var layers = sleep.intervals(in: interval, calendar: calendar).map { Self.record(.sleep, range($0)) }
        layers += day.busyEvents.map { Self.record(.meeting, range($0.interval), title: $0.event.title) }
        for focus in day.focus {
            let whole = range(focus.interval), planned = focus.overrunStart.map(minute) ?? whole.upperBound
            let split = min(max(planned, whole.lowerBound), whole.upperBound)
            layers.append(Self.record(.focus, whole.lowerBound..<split, title: focus.title, taskID: focus.taskID))
            layers.append(Self.record(.overtime, split..<whole.upperBound, title: focus.title, taskID: focus.taskID))
        }
        let spans = Self.resolve(layers.filter { !$0.range.isEmpty }, length: interval.duration / 60)
        self.spans = spans
        scenes = Self.scenes(spans)

        let finished = day.focus.filter { focus in
            // A session across midnight belongs to the day it ends.
            (focus.status == .completed || focus.status == .overrun) && focus.fullInterval.end <= interval.end
        }
        finishedFocusTimes = finished.map { minute($0.overrunStart ?? $0.interval.end) }
        func seconds(_ kind: Kind) -> TimeInterval {
            spans.reduce(0) { $1.kind == kind ? $0 + ($1.range.upperBound - $1.range.lowerBound) * 60 : $0 }
        }
        totals = Totals(
            focusSeconds: day.spentSeconds, focusCount: finished.count,
            meetingSeconds: seconds(.meeting), sleepSeconds: seconds(.sleep)
        )
        ticks = [0, 6, 12, 18].map { hour in
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: interval.start).map(minute) ?? Double(hour * 60)
        } + [interval.duration / 60]
    }

    public func span(at minute: Double) -> Span {
        spans.last { $0.range.lowerBound <= minute } ?? spans[0]
    }

    public func kind(at minute: Double) -> Kind { span(at: minute).kind }

    /// What the room shows, which bridges short gaps between records.
    func sceneKind(at minute: Double) -> Kind {
        (scenes.last { $0.range.lowerBound <= minute } ?? scenes[0]).kind
    }

    public func date(at minute: Double) -> Date { interval.start.addingTimeInterval(minute * 60) }

    /// The wall-clock hour, 24 at the end of the day.
    public func hour(at minute: Double) -> Double {
        guard minute < length else { return 24 }
        let parts = calendar.dateComponents([.hour, .minute, .second, .nanosecond], from: date(at: max(minute, 0)))
        let seconds = Double(parts.second ?? 0) + Double(parts.nanosecond ?? 0) / 1e9
        return Double(parts.hour ?? 0) + (Double(parts.minute ?? 0) + seconds / 60) / 60
    }

    // MARK: - Layers

    private static func record(_ kind: Kind, _ range: Range<Double>, title: String? = nil, taskID: UUID? = nil) -> Span {
        Span(kind: kind, range: range, record: range, title: title, taskID: taskID)
    }

    /// Flattens the layers into one gapless row.
    private static func resolve(_ layers: [Span], length: Double) -> [Span] {
        let edges = Set(layers.flatMap { [$0.range.lowerBound, $0.range.upperBound] } + [0, length]).sorted()
        var result: [Span] = []
        for (start, end) in zip(edges, edges.dropFirst()) {
            let top = layers.last { $0.range.lowerBound <= start && end <= $0.range.upperBound }
            let (kind, record) = (top?.kind ?? .rest, top?.record ?? start..<end)
            if let last = result.last, last.kind == kind, kind == .rest || last.record == record, last.taskID == top?.taskID {
                let range = last.range.lowerBound..<end
                result[result.count - 1] = Span(
                    kind: kind, range: range, record: kind == .rest ? range : record, title: last.title, taskID: last.taskID
                )
            } else {
                result.append(Span(kind: kind, range: start..<end, record: record, title: top?.title, taskID: top?.taskID))
            }
        }
        return result
    }

    private static func scenes(_ spans: [Span]) -> [Scene] {
        var result: [Scene] = []
        for (index, span) in spans.enumerated() {
            var kind = span.kind
            if !kind.isAtDesk, let previous = result.last {
                let held: Kind = previous.kind == .overtime ? .focus : previous.kind
                let isShortRest = kind == .rest && span.range.upperBound - span.range.lowerBound < shortGap
                if isShortRest || (held.isAtDesk && returnsSoon(spans, from: index)) { kind = held }
            }
            result.append(Scene(kind: kind, range: span.range))
        }
        return result
    }

    /// Whether the next desk record starts within a short gap that contains the span at `index`.
    private static func returnsSoon(_ spans: [Span], from index: Int) -> Bool {
        guard let next = spans[index...].first(where: { $0.kind.isAtDesk }),
              let previous = spans[..<index].last(where: { $0.kind.isAtDesk }) else { return false }
        return next.range.lowerBound - previous.range.upperBound < shortGap
    }
}

extension ScheduleDaySelection {
    /// The day on the Schedule page once it is over, or `nil` while it can still change.
    public func endedDay(at now: Date, calendar: Calendar) -> DateInterval? {
        guard let day = calendar.dateInterval(of: .day, for: day(at: now, calendar: calendar)), day.end <= now else { return nil }
        return day
    }
}
