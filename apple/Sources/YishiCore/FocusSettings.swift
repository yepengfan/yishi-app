import Foundation

public enum FocusEndBehavior: String, CaseIterable, Codable, Sendable {
    case automaticBreak
    case keepCounting
}

public struct FocusSettings: Codable, Equatable, Sendable {
    public static let focusRange = PomodoroEngine.minFocusDurationMinutes...PomodoroEngine.maxFocusDurationMinutes
    public static let breakRange = 1...30

    public let focusMinutes: Int
    public let breakMinutes: Int
    public let endBehavior: FocusEndBehavior

    public init(focusMinutes: Int = 25, breakMinutes: Int = 5, endBehavior: FocusEndBehavior = .automaticBreak) {
        self.focusMinutes = PomodoroEngine.clampedFocusDurationMinutes(focusMinutes)
        self.breakMinutes = min(Self.breakRange.upperBound, max(Self.breakRange.lowerBound, breakMinutes))
        self.endBehavior = endBehavior
    }
}
