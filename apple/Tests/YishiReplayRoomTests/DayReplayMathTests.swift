import Testing
@testable import YishiReplayRoom

@Suite("Day replay math")
struct DayReplayMathTests {
    @Test(arguments: [
        (0, 0x0000), (-0.0, 0x8000), (1, 0x3C00), (-2, 0xC000), (0.5, 0x3800), (5.4, 0x4566), (0.1, 0x2E66),
        // Halfway between two halves goes to the even one.
        (1 + 0x1p-11, 0x3C00), (1 + 0x3p-11, 0x3C02), (1 + 0x1.002p-11, 0x3C01),
        // The largest half, the last value that rounds to it, and overflow.
        (65_504, 0x7BFF), (65_519, 0x7BFF), (65_520, 0x7C00), (-.infinity, 0xFC00),
        // The smallest normal half, subnormals, and underflow.
        (0x1p-14, 0x0400), (0x1p-15, 0x0200), (0x1p-24, 0x0001), (0x1p-25, 0x0000), (0x1.8p-24, 0x0002),
    ] as [(Float, UInt16)])
    func aFloatRoundsToTheNearestHalf(value: Float, bits: UInt16) {
        #expect(halfBits([SIMD4(repeating: value)]) == [SIMD4(repeating: bits)])
    }

    @Test func texelsKeepTheirOrder() {
        #expect(halfBits([[0, 1, 2, 3], [4, 5, 6, 7]]) == [
            [0x0000, 0x3C00, 0x4000, 0x4200], [0x4400, 0x4500, 0x4600, 0x4700],
        ])
        #expect(halfBits([]).isEmpty)
    }
}
