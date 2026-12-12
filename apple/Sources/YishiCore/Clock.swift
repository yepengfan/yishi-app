import Foundation

/// Abstraction over wall-clock time for deterministic testing and previews.
public protocol FocusClock: Sendable {
    func now() -> Date
    func delay(until date: Date) -> TimeInterval
    func systemDate(for date: Date) -> Date
}

public extension FocusClock {
    func systemDate(for date: Date) -> Date { date }

    func delay(until date: Date) -> TimeInterval {
        max(0, date.timeIntervalSince(now()))
    }
}

#if DEBUG
public struct AcceleratedFocusClock: FocusClock {
    private let start: Date
    private let origin = ContinuousClock.now
    private let rate: Double

    public init(start: Date, rate: Double) {
        self.start = start
        self.rate = max(1, rate)
    }

    public func now() -> Date {
        let elapsed = origin.duration(to: .now).components
        let seconds = Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
        return start.addingTimeInterval(seconds * rate)
    }

    public func delay(until date: Date) -> TimeInterval {
        max(0, date.timeIntervalSince(now()) / rate)
    }

    public func systemDate(for date: Date) -> Date {
        start.addingTimeInterval(date.timeIntervalSince(start) / rate)
    }
}
#endif

/// Production clock backed by the system wall clock.
public struct SystemFocusClock: FocusClock, Sendable {
    public init() {}

    public func now() -> Date {
        Date()
    }
}

/// Thread-safe controllable clock for deterministic unit tests and snapshots.
public final class ManualFocusClock: FocusClock, @unchecked Sendable {
    private let lock = NSLock()
    private var currentDate: Date

    public init(initialDate: Date) {
        self.currentDate = initialDate
    }

    public func now() -> Date {
        lock.withLock {
            currentDate
        }
    }

    public func set(_ date: Date) {
        lock.withLock {
            currentDate = date
        }
    }

    public func advance(by interval: TimeInterval) {
        lock.withLock {
            currentDate = currentDate.addingTimeInterval(interval)
        }
    }
}

/// Aligns the live menu-bar label with the next wall-clock second.
public enum MenuBarTimerRefresh {
    public static func delayToNextSecond(after now: Date) -> TimeInterval {
        let seconds = now.timeIntervalSinceReferenceDate
        return floor(seconds) + 1 - seconds
    }
}
