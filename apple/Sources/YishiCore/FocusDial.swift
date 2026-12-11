import Foundation

/// Result of applying gentle magnetic boundary snapping to a dragged dial minute angle.
public struct DialSnapResult: Sendable, Equatable {
    public let minutes: Int
    public let snappedToBoundary: Bool

    public init(minutes: Int, snappedToBoundary: Bool) {
        self.minutes = minutes
        self.snappedToBoundary = snappedToBoundary
    }
}

public enum FocusDial {
    private static let degreesPerMinute = 6.0
    private static let snapTolerance = 1.2

    public struct Drag {
        private var previousAngle: Double
        private var rawMinutes: Double

        public init(startAngle: Double, durationMinutes: Int) {
            previousAngle = startAngle
            rawMinutes = Double(durationMinutes)
        }

        public mutating func move(to angle: Double) -> Double {
            let delta = (angle - previousAngle).remainder(dividingBy: 360)
            previousAngle = angle
            rawMinutes = FocusDial.clamp(rawMinutes - delta / degreesPerMinute)
            return rawMinutes
        }
    }

    public struct Face {
        private let remainingSeconds: TimeInterval

        public init(remainingSeconds: TimeInterval) {
            self.remainingSeconds = remainingSeconds
        }

        public var remainingMinutes: Double { remainingSeconds / 60 }
        public var isOverrun: Bool { remainingSeconds < 0 }
        public var rotation: Double { FocusDial.angle(for: -remainingMinutes) }

        public func angle(for value: Double) -> Double {
            FocusDial.angle(for: value - remainingMinutes)
        }

        public var tickValues: Range<Int> {
            let first = isOverrun ? Int(ceil(remainingMinutes - 30)) : 0
            return first..<(first + 60)
        }

        public var bandAngles: ClosedRange<Double> {
            if isOverrun {
                return -rotation...min(0, 360 - rotation)
            }
            return 0...(-rotation)
        }

        public var timeText: String {
            let seconds = Int(isOverrun ? floor(-remainingSeconds) : ceil(remainingSeconds))
            return FocusText.clock(seconds: seconds, showHours: false)
        }
    }

    public struct SnapTarget {
        public let minute: Int
        fileprivate let offset: Double
    }

    public static func angle(for value: Double) -> Double {
        value * degreesPerMinute
    }

    public static func pointerAngle(x: Double, y: Double) -> Double {
        atan2(x, -y) * 180 / .pi
    }

    public static func clamp(_ minutes: Double) -> Double {
        min(Double(PomodoroEngine.maxFocusDurationMinutes), max(Double(PomodoroEngine.minFocusDurationMinutes), minutes))
    }

    public static func snapTargets(start: Date, busyEvents: [CalendarEvent]) -> [SnapTarget] {
        busyEvents.flatMap { event in
            let begins = event.startDate.timeIntervalSince(start) / 60
            let ends = event.endDate.timeIntervalSince(start) / 60
            // Stay on the clear side of a boundary when it falls between whole minutes.
            return [SnapTarget(minute: Int(floor(begins)), offset: begins), SnapTarget(minute: Int(ceil(ends)), offset: ends)]
        }
        .filter { (Double(PomodoroEngine.minFocusDurationMinutes)...Double(PomodoroEngine.maxFocusDurationMinutes))
            .contains($0.offset) }
        .sorted { $0.offset < $1.offset }
    }

    public static func selection(rawMinutes: Double, targets: [SnapTarget]) -> DialSnapResult {
        let clamped = clamp(rawMinutes)
        let closest = targets.min { abs($0.offset - clamped) < abs($1.offset - clamped) }
        if let closest, abs(closest.offset - clamped) <= snapTolerance {
            return DialSnapResult(minutes: closest.minute, snappedToBoundary: true)
        }
        return DialSnapResult(minutes: Int(clamped.rounded()), snappedToBoundary: false)
    }

    /// Each arc begins on the counterclockwise side of the index, with zero at the session start.
    public static func meetingArcs(start: Date, now: Date, busyEvents: [CalendarEvent]) -> [ClosedRange<Double>] {
        let lower = max(start, now)
        let upper = lower.addingTimeInterval(Double(PomodoroEngine.maxFocusDurationMinutes) * 60)
        return busyEvents.compactMap { event in
            let begins = max(lower, event.startDate).timeIntervalSince(start) / 60
            let ends = min(upper, event.endDate).timeIntervalSince(start) / 60
            guard ends > begins else { return nil }
            return angle(for: -ends)...angle(for: -begins)
        }
    }

    public static func meetingRotation(sessionStart: Date, now: Date) -> Double {
        angle(for: max(0, now.timeIntervalSince(sessionStart)) / 60)
    }

    public static func runningInfo(
        now: Date,
        remainingSeconds: TimeInterval,
        busyEvents: [CalendarEvent]
    ) -> String {
        if remainingSeconds < 0 { return String(localized: "Overrun", bundle: .module) }
        if let current = busyEvents.first(where: { $0.startDate <= now && now < $0.endDate }) {
            return String(localized: "\(current.title) in progress", bundle: .module)
        }
        let end = now.addingTimeInterval(remainingSeconds)
        if let next = busyEvents.first(where: { $0.startDate > now && $0.startDate < end }) {
            let minutes = Int(ceil(next.startDate.timeIntervalSince(now) / 60))
            return String(localized: "\(next.title) in \(FocusText.minutes(minutes))", bundle: .module)
        }
        return ""
    }
}
