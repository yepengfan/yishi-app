import Testing
@testable import YishiUI

@Suite("Day replay light")
struct DayReplayLightTests {
    @Test func contrastMatchesTheReferenceValues() {
        #expect(DayReplayLight.contrast([1, 1, 1], [0, 0, 0]) == 21)
        #expect(DayReplayLight.contrast([0.5, 0.5, 0.5], [0.5, 0.5, 0.5]) == 1)
    }

    @Test func keyframesMeetWithoutAJump() {
        for minute in 1...1_440 {
            let before = DayReplayLight.at(hour: Float(minute - 1) / 60), after = DayReplayLight.at(hour: Float(minute) / 60)
            #expect(abs(before.sunPower - after.sunPower) < 0.2, "at \(minute)")
        }
    }
}
