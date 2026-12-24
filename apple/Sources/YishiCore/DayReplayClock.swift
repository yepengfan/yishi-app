import Foundation
import Observation

/// Replay transport. One second of playback is one hour of the day.
@MainActor
@Observable
public final class DayReplayClock {
    private static let minutesPerSecond = 60.0

    /// Minutes in the day.
    public let length: Double
    public private(set) var isPlaying = false
    private var anchorMinute = 0.0
    private var anchorDate: Date?

    public init(length: Double) { self.length = length }

    public func minute(at date: Date) -> Double {
        guard isPlaying, let anchorDate else { return anchorMinute }
        return min(length, anchorMinute + date.timeIntervalSince(anchorDate) * Self.minutesPerSecond)
    }

    public func isFinished(at date: Date) -> Bool { minute(at: date) >= length }

    public func remainingTime(at date: Date) -> TimeInterval { (length - minute(at: date)) / Self.minutesPerSecond }

    /// When playback reaches the end of the day, or nil while paused. Play, seek and step all move it, so work that
    /// waits for the end of the day can key on it.
    public var endDate: Date? {
        guard isPlaying, let anchorDate else { return nil }
        return anchorDate.addingTimeInterval((length - anchorMinute) / Self.minutesPerSecond)
    }

    /// Plays from here, or from the start once the day has ended.
    public func play(at date: Date) {
        anchorMinute = isFinished(at: date) ? 0 : minute(at: date)
        anchorDate = date
        isPlaying = true
    }

    public func pause(at date: Date) {
        anchorMinute = minute(at: date)
        anchorDate = nil
        isPlaying = false
    }

    public func toggle(at date: Date) {
        if isPlaying, !isFinished(at: date) { pause(at: date) } else { play(at: date) }
    }

    public func seek(to minute: Double, at date: Date) {
        anchorMinute = min(max(minute, 0), length)
        if isPlaying { anchorDate = date }
        settle(at: date)
    }

    public func step(hours: Int, at date: Date) {
        seek(to: minute(at: date) + Double(hours) * 60, at: date)
    }

    /// Stops the transport once playback has reached the end of the day.
    public func settle(at date: Date) {
        if isPlaying, isFinished(at: date) { pause(at: date) }
    }
}
