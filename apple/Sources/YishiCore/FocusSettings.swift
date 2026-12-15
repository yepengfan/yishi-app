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
    public var timerAlertsEnabled: Bool

    public init(
        focusMinutes: Int = 25,
        breakMinutes: Int = 5,
        endBehavior: FocusEndBehavior = .automaticBreak,
        timerAlertsEnabled: Bool = true
    ) {
        self.focusMinutes = PomodoroEngine.clampedFocusDurationMinutes(focusMinutes)
        self.breakMinutes = min(Self.breakRange.upperBound, max(Self.breakRange.lowerBound, breakMinutes))
        self.endBehavior = endBehavior
        self.timerAlertsEnabled = timerAlertsEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case focusMinutes, breakMinutes, endBehavior, timerAlertsEnabled
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            focusMinutes: try values.decode(Int.self, forKey: .focusMinutes),
            breakMinutes: try values.decode(Int.self, forKey: .breakMinutes),
            endBehavior: try values.decode(FocusEndBehavior.self, forKey: .endBehavior),
            timerAlertsEnabled: try values.decodeIfPresent(Bool.self, forKey: .timerAlertsEnabled) ?? true
        )
    }
}
