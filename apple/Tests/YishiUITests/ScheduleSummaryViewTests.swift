import CoreGraphics
import Foundation
import SwiftUI
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct ScheduleSummaryViewTests {
    @Test
    func aMetricWithNoTimeStillShowsItsTrack() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let empty = ScheduleDay(day: now, now: now, calendar: calendar, events: [], sessions: [], activeSession: nil)
        let renderer = ImageRenderer(
            content: ScheduleSummaryView(model: empty, authorization: .fullAccess, isFuture: false).frame(width: 360)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        let alphas = try bottomRowAlphas(image)
        // Calendar and Timed each end in a 4 pt capsule track, empty or not.
        #expect(alphas[image.width / 4] > 0, "The Calendar track is missing: \(alphas[image.width / 4]).")
        #expect(alphas[image.width * 3 / 4] > 0, "The Timed track is missing: \(alphas[image.width * 3 / 4]).")
    }

    /// The alpha of each pixel two points above the bottom edge, inside the tracks.
    private func bottomRowAlphas(_ image: CGImage) throws -> [UInt8] {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        // Bitmap rows start at the top of the image.
        let row = height - 1 - 2
        return (0..<width).map { pixels[(row * width + $0) * 4 + 3] }
    }
}
