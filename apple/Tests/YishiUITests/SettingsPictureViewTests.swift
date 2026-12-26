import SwiftUI
import Testing
import YishiCore
@testable import YishiUI

@MainActor
@Suite("Settings picture views")
struct SettingsPictureViewTests {
    @Test func hourTicksFollowTheClockStyle() {
        let ticks = { (locale: String) in
            SleepDayPicture.ticks.map { SleepDayPicture.label(hour: $0, locale: Locale(identifier: locale)) }
        }
        #expect(ticks("zh_CN") == ["12", "18", "0", "6", "12"])
        #expect(ticks("en_US@hours=h23") == ["12", "18", "0", "6", "12"])
        #expect(ticks("en_US").map { $0.replacing("\u{202F}", with: " ") } == ["12 PM", "6 PM", "12 AM", "6 AM", "12 PM"])
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func theRoundReadsFromTheLeadingEdge(direction: LayoutDirection) throws {
        let settings = FocusSettings(focusMinutes: 30, breakMinutes: 10, endBehavior: .automaticBreak)
        let bar = try Bar(FocusRoundBar(round: FocusRoundPicture(settings: settings)), direction: direction)
        // Terracotta is redder than it is blue, slate the other way round.
        #expect(bar.isWarm(at: 0.1))
        #expect(bar.isWarm(at: 0.7))
        #expect(bar.isCool(at: 0.8))
        #expect(bar.isCool(at: 0.95))
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func overtimeFadesTowardTheTrailingEdge(direction: LayoutDirection) throws {
        let settings = FocusSettings(focusMinutes: 30, endBehavior: .keepCounting)
        let bar = try Bar(FocusRoundBar(round: FocusRoundPicture(settings: settings)), direction: direction)
        #expect(bar.isWarm(at: 0.6))
        #expect(bar.isCool(at: 0.72))
        #expect(bar.alpha(at: 0.72) > 0.8)
        #expect(bar.alpha(at: 0.85) < bar.alpha(at: 0.72))
        #expect(bar.alpha(at: 0.97) < 0.2)
    }

    @Test(arguments: [(60, 1), (1, 30)])
    func theShortestPartStaysVisible(focus: Int, rest: Int) throws {
        let settings = FocusSettings(focusMinutes: focus, breakMinutes: rest)
        let bar = try Bar(FocusRoundBar(round: FocusRoundPicture(settings: settings)), direction: .leftToRight)
        #expect(bar.isWarm(at: focus == 1 ? 0.013 : 0.5))
        #expect(bar.isCool(at: rest == 1 ? 0.993 : 0.5))
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func sleepFillsItsPartOfTheDay(direction: LayoutDirection) throws {
        // 11 PM to 7 AM is 11 to 19 hours after noon.
        let bar = try Bar(SleepDayBar(sleep: SleepSchedule()), direction: direction)
        #expect(!bar.isCool(at: 10.5 / 24))
        #expect(bar.isCool(at: 11.5 / 24))
        #expect(bar.isCool(at: 18.5 / 24))
        #expect(!bar.isCool(at: 19.5 / 24))
        let none = try Bar(SleepDayBar(sleep: SleepSchedule(bedtime: 60, wakeTime: 60)), direction: direction)
        #expect(!stride(from: 0.02, to: 1, by: 0.02).contains(where: none.isCool))
    }

    /// The pixels along the middle of a drawn bar, from its leading edge.
    @MainActor
    private struct Bar {
        private var pixels: [[Double]] = []

        init(_ view: some View, direction: LayoutDirection) throws {
            let renderer = ImageRenderer(content: view.frame(width: 300)
                .environment(\.layoutDirection, direction).environment(\.colorScheme, .light))
            let image = try #require(renderer.cgImage)
            var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            try bytes.withUnsafeMutableBytes { buffer in
                let context = try #require(CGContext(
                    data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ))
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            }
            let row = image.height / 2 * image.width * 4
            pixels = (0..<image.width).map { x in (0..<4).map { Double(bytes[row + x * 4 + $0]) / 255 } }
            if direction == .rightToLeft { pixels.reverse() }
        }

        private func pixel(at share: Double) -> [Double] { pixels[Int(share * Double(pixels.count))] }
        func alpha(at share: Double) -> Double { pixel(at: share)[3] }
        func isWarm(at share: Double) -> Bool { pixel(at: share)[0] > pixel(at: share)[2] + 0.1 }
        func isCool(at share: Double) -> Bool { pixel(at: share)[2] > pixel(at: share)[0] + 0.05 }
    }
}
