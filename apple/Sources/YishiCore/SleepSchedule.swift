import Foundation

/// Usual bedtime and wake time as wall-clock minutes after midnight.
///
/// Bedtime may be before or after midnight. Equal times mean no sleep.
public struct SleepSchedule: Codable, Equatable, Sendable {
    public static let minutesPerDay = 24 * 60

    public let bedtime: Int
    public let wakeTime: Int

    public init(bedtime: Int = 23 * 60, wakeTime: Int = 7 * 60) {
        self.bedtime = Self.wrapped(bedtime)
        self.wakeTime = Self.wrapped(wakeTime)
    }

    public var isEmpty: Bool { bedtime == wakeTime }

    /// The parts of a noon-to-noon day spent asleep, in minutes after noon. Only sleep across noon has two parts.
    public var minutesAfterNoon: [Range<Int>] {
        guard !isEmpty else { return [] }
        let start = Self.wrapped(bedtime - Self.minutesPerDay / 2)
        let end = start + Self.wrapped(wakeTime - bedtime)
        guard end > Self.minutesPerDay else { return [start..<end] }
        return [0..<end - Self.minutesPerDay, start..<Self.minutesPerDay]
    }

    /// The parts of a day spent asleep, at that day's own wall-clock times.
    public func intervals(in day: DateInterval, calendar: Calendar) -> [DateInterval] {
        guard !isEmpty else { return [] }
        // Last night can reach into this day, and tonight begins on it.
        return [-1, 0].compactMap { offset in
            guard let night = calendar.date(byAdding: .day, value: offset, to: day.start),
                  let morning = bedtime < wakeTime ? night : calendar.date(byAdding: .day, value: 1, to: night),
                  let asleep = Self.date(bedtime, on: night, calendar: calendar),
                  let awake = Self.date(wakeTime, on: morning, calendar: calendar) else { return nil }
            let start = max(asleep, day.start), end = min(awake, day.end)
            return start < end ? DateInterval(start: start, end: end) : nil
        }
    }

    private static func date(_ minutes: Int, on day: Date, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)
    }

    private static func wrapped(_ minutes: Int) -> Int {
        let remainder = minutes % minutesPerDay
        return remainder < 0 ? remainder + minutesPerDay : remainder
    }
}
