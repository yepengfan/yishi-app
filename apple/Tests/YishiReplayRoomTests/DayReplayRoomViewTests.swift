import CoreGraphics
import Testing
@testable import YishiReplayRoom

@MainActor
struct DayReplayRoomViewTests {
    @Test func anOrdinaryWindowRendersAtFullResolution() {
        #expect(DayReplayRoomCanvas.renderScale(size: CGSize(width: 378, height: 560), displayScale: 3) == 1)
        #expect(DayReplayRoomCanvas.renderScale(size: .zero, displayScale: 2) == 1)
    }

    @Test func aLargeWindowStopsAtThreeMillionPixels() {
        let size = CGSize(width: 2560, height: 1300)
        let scale = DayReplayRoomCanvas.renderScale(size: size, displayScale: 2)
        #expect(scale < 1)
        #expect(abs(size.width * size.height * 4 * scale * scale - 3_000_000) < 1)
    }
}
