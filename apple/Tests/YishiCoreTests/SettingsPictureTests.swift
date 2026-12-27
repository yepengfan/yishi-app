import Foundation
import Testing
@testable import YishiCore

@Suite("Settings pictures")
struct SettingsPictureTests {
    @Test(arguments: [(25, 5), (1, 1), (1, 30), (60, 1), (60, 30)])
    func theBreakPartsKeepTheProportionOfTheMinutes(focus: Int, rest: Int) {
        let round = FocusRoundPicture(settings: FocusSettings(focusMinutes: focus, breakMinutes: rest))
        #expect(round.focusShare == Double(focus) / Double(focus + rest))
        #expect(!round.isOpenEnded)
    }

    @Test(arguments: [1, 17, 18, 25, 60])
    func overtimeIsOpenEndedAndIgnoresTheBreakLength(focus: Int) {
        let rounds = [1, 30].map { rest in
            FocusRoundPicture(settings: FocusSettings(focusMinutes: focus, breakMinutes: rest, endBehavior: .keepCounting))
        }
        #expect(rounds[0] == rounds[1])
        #expect(rounds[0].isOpenEnded)
        #expect(rounds[0].focusShare > 0 && rounds[0].focusShare < 1)
    }

    @Test func overtimeKeepsOneShapeForEverydayFocusLengths() {
        let shares = [25, 60].map {
            FocusRoundPicture(settings: FocusSettings(focusMinutes: $0, endBehavior: .keepCounting)).focusShare
        }
        #expect(abs(shares[0] - 1 / 1.45) < 0.000_1)
        #expect(abs(shares[1] - 1 / 1.45) < 0.000_1)
    }

    /// The usual sleep, then the parts of a noon-to-noon day in minutes after noon.
    @Test(arguments: [
        (SleepSchedule(bedtime: 1_380, wakeTime: 420), [660..<1_140]),
        (SleepSchedule(bedtime: 30, wakeTime: 510), [750..<1_230]),
        (SleepSchedule(bedtime: 720, wakeTime: 719), [0..<1_439]),
        (SleepSchedule(bedtime: 780, wakeTime: 720), [60..<1_440]),
        (SleepSchedule(bedtime: 660, wakeTime: 840), [0..<120, 1_380..<1_440]),
        (SleepSchedule(bedtime: 0, wakeTime: 720), [720..<1_440]),
        (SleepSchedule(bedtime: 1_439, wakeTime: 0), [719..<720]),
    ] as [(SleepSchedule, [Range<Int>])])
    func sleepIsPlacedOnADayFromNoonToNoon(sleep: SleepSchedule, expected: [Range<Int>]) {
        #expect(sleep.minutesAfterNoon == expected)
    }

    @Test(arguments: [0, 720, 1_380])
    func equalTimesLeaveSleepOut(time: Int) {
        let sleep = SleepSchedule(bedtime: time, wakeTime: time)
        #expect(sleep.isEmpty)
        #expect(sleep.minutesAfterNoon.isEmpty)
        #expect(!SleepSchedule().isEmpty)
    }
}
