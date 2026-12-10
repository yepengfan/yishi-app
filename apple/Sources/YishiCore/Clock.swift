import Foundation

/// Abstraction over wall-clock time for deterministic testing and previews.
public protocol FocusClock: Sendable {
    func now() -> Date
}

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
