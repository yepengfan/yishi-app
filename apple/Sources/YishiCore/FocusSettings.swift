import Foundation

public enum FocusEndBehavior: String, CaseIterable, Codable, Sendable {
    case automaticBreak
    case keepCounting
}

public struct FocusSettings: Codable, Equatable, Sendable {
    public static let focusRange = PomodoroEngine.minFocusDurationMinutes...PomodoroEngine.maxFocusDurationMinutes
    public static let breakRange = 1...30

    public var focusMinutes: Int {
        didSet { focusMinutes = PomodoroEngine.clampedFocusDurationMinutes(focusMinutes) }
    }
    public var breakMinutes: Int {
        didSet { breakMinutes = Self.clampedBreak(breakMinutes) }
    }
    public var endBehavior: FocusEndBehavior
    public var timerAlertsEnabled: Bool
    /// Usual sleep times. The day replay draws them, and nothing else reads them.
    public var sleep: SleepSchedule

    public init(
        focusMinutes: Int = 25,
        breakMinutes: Int = 5,
        endBehavior: FocusEndBehavior = .automaticBreak,
        timerAlertsEnabled: Bool = true,
        sleep: SleepSchedule = SleepSchedule()
    ) {
        self.focusMinutes = PomodoroEngine.clampedFocusDurationMinutes(focusMinutes)
        self.breakMinutes = Self.clampedBreak(breakMinutes)
        self.endBehavior = endBehavior
        self.timerAlertsEnabled = timerAlertsEnabled
        self.sleep = sleep
    }

    private static func clampedBreak(_ minutes: Int) -> Int {
        min(breakRange.upperBound, max(breakRange.lowerBound, minutes))
    }

    private enum CodingKeys: String, CodingKey {
        case focusMinutes, breakMinutes, endBehavior, timerAlertsEnabled, sleep
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            focusMinutes: try values.decode(Int.self, forKey: .focusMinutes),
            breakMinutes: try values.decode(Int.self, forKey: .breakMinutes),
            endBehavior: try values.decode(FocusEndBehavior.self, forKey: .endBehavior),
            timerAlertsEnabled: try values.decodeIfPresent(Bool.self, forKey: .timerAlertsEnabled) ?? true,
            sleep: try values.decodeIfPresent(SleepSchedule.self, forKey: .sleep) ?? SleepSchedule()
        )
    }
}
