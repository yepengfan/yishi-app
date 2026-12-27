import SwiftUI
import Testing
@testable import YishiCore
@testable import YishiLiveActivity

@MainActor
@Suite("The Live Activity card draws the dots in the order the blocks happened")
struct FocusLiveActivityDotOrderTests {
    private enum Dot { case completed, partial, running }

    private func snapshot(_ finished: [EffortPip.Kind], mode: FocusLiveActivitySnapshot.Mode) -> FocusLiveActivitySnapshot {
        let start = Date(timeIntervalSince1970: 1_765_171_200)
        return FocusLiveActivitySnapshot(
            sessionID: UUID(), taskTitle: "Report", mode: mode, startedAt: start,
            plannedEndAt: start.addingTimeInterval(1_500), pausedRemainingSeconds: mode == .paused ? 600 : nil,
            completedPomodoros: finished.count { $0 == .completed }, partialEffort: .init(finished: finished),
            estimatedPomodoros: finished.count
        )
    }

    @Test(arguments: [true, false])
    func cardDrawsAnEarlyStopBeforeALaterCompletedBlock(onLockScreen: Bool) throws {
        let placement: FocusLiveActivityCard.Placement = onLockScreen ? .lockScreen : .expandedIsland
        let finished: [EffortPip.Kind] = [.completed, .partial(actualSeconds: 750), .completed]
        #expect(try dots(snapshot(finished, mode: .paused), placement) == [.completed, .partial, .completed, .running])
        #expect(try dots(snapshot(finished, mode: .breakOver), placement) == [.completed, .partial, .completed])
    }

    /// Reads the bottom row of circles in the trailing column of the card.
    private func dots(_ snapshot: FocusLiveActivitySnapshot, _ placement: FocusLiveActivityCard.Placement) throws -> [Dot] {
        let scale = 8
        let renderer = ImageRenderer(content: FocusLiveActivityCard(snapshot: snapshot, placement: placement).frame(width: 360))
        renderer.scale = CGFloat(scale)
        let image = try #require(renderer.cgImage)
        let bitmap = try #require(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = try #require(bitmap.data).assumingMemoryBound(to: UInt8.self)
        func isInked(_ column: Int, _ row: Int) -> Bool { data[(row * image.width + column) * 4 + 3] > 128 }

        let trailing = (image.width - 80 * scale)..<image.width
        let bottom = try #require((0..<image.height).last { row in trailing.contains { isInked($0, row) } })
        let rows = (bottom - 6 * scale + 1)...bottom
        var circles: [ClosedRange<Int>] = []
        for column in trailing where rows.contains(where: { isInked(column, $0) }) {
            if let last = circles.last, last.upperBound == column - 1 {
                circles[circles.count - 1] = last.lowerBound...column
            } else {
                circles.append(column...column)
            }
        }
        #expect(circles.allSatisfy { abs($0.count - 6 * scale) <= 2 })
        let middle = bottom - 3 * scale
        return circles.map { circle in
            let center = (circle.lowerBound + circle.upperBound) / 2
            guard isInked(center + 3 * scale / 2, middle) else { return .running }
            return isInked(center - 3 * scale / 2, middle) ? .completed : .partial
        }
    }
}
