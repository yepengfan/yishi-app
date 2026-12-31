import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import YishiUI

@MainActor
struct ScheduleBlockLabelTests {
    private static let pointsPerHour: CGFloat = 96

    /// A 25-minute timer often ends a fraction of a second early.
    @Test(arguments: [24 * 60 + 59, 25 * 60 - 0.2, 25 * 60] as [TimeInterval])
    func aFocusSessionShowsItsTimeRange(seconds: TimeInterval) throws {
        let height = seconds / 3600 * Self.pointsPerHour
        #expect(try showsTimeRange(height: height))
    }

    /// Near the limit a block shows either its title alone or both lines whole.
    @Test
    func blocksAroundTheLimitCutNoText() throws {
        let tall = try inkedRows(height: 80)
        let title = try inkedRows(height: 80, timeRange: "")
        let textEnd = try #require(tall.last) + 1
        var limits: [CGFloat] = []
        for height in stride(from: CGFloat(24), through: 60, by: 0.5) {
            let rows = try inkedRows(height: height)
            if rows == title { continue }
            #expect(rows == tall, "The text at \\(height) points is cut.")
            #expect(height >= CGFloat(textEnd) / Self.scale)
            limits.append(height)
        }
        let limit = try #require(limits.first)
        #expect(limit <= CGFloat(textEnd) / Self.scale + 6, "A block of \\(limit) points had room for both lines.")
        #expect(limits.count == Int((60 - limit) * 2) + 1, "Every block above the limit shows both lines.")
    }

    private static let scale: CGFloat = 2

    private func showsTimeRange(height: CGFloat) throws -> Bool {
        try inkedRows(height: height) != inkedRows(height: height, timeRange: "")
    }

    /// The pixel rows with text, from the top.
    private func inkedRows(height: CGFloat, timeRange: String = "11:29 - 11:54 am") throws -> [Int] {
        let renderer = ImageRenderer(
            content: ScheduleBlockLabel(title: "System Design", timeRange: timeRange, height: height)
                .frame(width: 160, height: height)
        )
        renderer.scale = Self.scale
        let image = try #require(renderer.cgImage)
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(
            data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return (0..<image.height).filter { row in
            (0..<image.width).contains { pixels[(row * image.width + $0) * 4 + 3] > 0 }
        }
    }
}
