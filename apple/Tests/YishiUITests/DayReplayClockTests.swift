import Testing
@testable import YishiUI

/// The clock of the replay sits on the rendered room, so its contrast is checked against room pixels.
@Suite("Day replay clock")
struct DayReplayClockTests {
    /// Darkest and brightest room pixels under the digits every 10 minutes, as sRGB gray levels.
    ///
    /// Measured from the rendered room without the clock: 5th and 95th percentile of luminance under the digits, at
    /// the default and the largest text size, for sleep, rest, focus, overtime and meeting, in stages of 351x300,
    /// 378x428, 812x430 and 1000x880 points. Measure again when the light, the camera or the walls change.
    private static let pixels: [(dark: Double, bright: Double)] = [
        (18, 144), (18, 144), (19, 143), (19, 143), (19, 143), (19, 143),
        (19, 143), (20, 142), (20, 142), (20, 142), (20, 142), (20, 142),
        (20, 142), (21, 141), (21, 141), (21, 141), (21, 141), (22, 141),
        (22, 140), (23, 140), (23, 140), (23, 140), (23, 140), (23, 140),
        (23, 139), (23, 139), (24, 139), (24, 139), (24, 138), (28, 138),
        (31, 138), (30, 138), (31, 141), (30, 146), (31, 157), (32, 167),
        (33, 177), (39, 190), (45, 199), (49, 205), (56, 209), (62, 213),
        (66, 214), (70, 216), (74, 217), (76, 219), (79, 223), (83, 226),
        (88, 229), (93, 232), (98, 235), (101, 238), (102, 241), (99, 242),
        (94, 241), (87, 239), (85, 239), (84, 238), (82, 237), (82, 236),
        (81, 235), (82, 234), (80, 234), (81, 233), (81, 233), (79, 233),
        (81, 233), (81, 233), (82, 233), (83, 233), (84, 233), (85, 233),
        (85, 233), (88, 233), (89, 233), (90, 233), (90, 233), (89, 233),
        (91, 233), (93, 232), (93, 232), (93, 232), (93, 232), (94, 231),
        (94, 231), (95, 231), (99, 231), (100, 231), (104, 230), (102, 230),
        (112, 230), (112, 230), (114, 229), (119, 229), (117, 228), (114, 226),
        (111, 225), (109, 224), (107, 221), (104, 220), (101, 218), (98, 215),
        (95, 212), (91, 209), (87, 206), (82, 202), (76, 199), (73, 194),
        (71, 194), (68, 194), (68, 204), (68, 210), (70, 214), (71, 215),
        (70, 214), (70, 213), (69, 210), (69, 207), (59, 207), (47, 207),
        (44, 207), (41, 207), (38, 207), (35, 208), (31, 208), (28, 208),
        (24, 209), (24, 209), (24, 209), (24, 209), (23, 209), (23, 208),
        (23, 208), (22, 207), (21, 207), (21, 208), (21, 206), (20, 183),
        (20, 145), (20, 143), (19, 143), (19, 143), (19, 144), (19, 144),
        (18, 144),
    ]

    @Test func theDigitsReadOverTheRoomAtEveryMinute() {
        for minute in 0...1_440 {
            let index = min(minute / 10, 143), part = Double(minute - index * 10) / 10
            let (before, after) = (Self.pixels[index], Self.pixels[index + 1])
            let clock = DayReplayClockStyle(hour: Double(minute) / 60)
            let dark = before.dark + (after.dark - before.dark) * part
            let bright = before.bright + (after.bright - before.bright) * part
            for level in [dark, bright] {
                let pixel = clock.veil.map { $0 * clock.veilOpacity + level / 255 * (1 - clock.veilOpacity) }
                let contrast = DayReplayLight.contrast(clock.ink, pixel)
                // WCAG asks for 3:1 on large text.
                #expect(contrast >= 3, "\(minute / 60):\(minute % 60) over gray \(level) has \(contrast)")
            }
        }
    }

    @Test func theDigitsAreWhiteAtNightAndBrownByDay() {
        #expect(DayReplayClockStyle(hour: 0).ink == [1, 1, 1])
        #expect(DayReplayClockStyle(hour: 24).ink == [1, 1, 1])
        #expect(DayReplayClockStyle(hour: 12).ink == [40.0 / 255, 27.0 / 255, 20.0 / 255])
    }

    @Test func theNightNeedsNoVeil() {
        for hour in [0, 2, 5, 23.5, 24] { #expect(DayReplayClockStyle(hour: hour).veilOpacity == 0) }
    }

    @Test func theVeilNeverHidesTheRoom() {
        for minute in 0...1_440 { #expect(DayReplayClockStyle(hour: Double(minute) / 60).veilOpacity <= 0.35) }
    }
}
