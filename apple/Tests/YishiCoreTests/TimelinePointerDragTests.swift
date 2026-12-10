import Testing
@testable import YishiCore

struct TimelinePointerDragTests {
    @Test("Mouse drag matches pointer displacement in both directions and reverses immediately at an edge")
    func mouseDragOffset() {
        var drag = TimelinePointerDrag(initialOffset: 200, maximumOffset: 500)
        #expect(drag.move(to: 35) == 165)
        #expect(drag.move(to: -50) == 250)
        #expect(drag.move(to: -350) == 500)
        #expect(drag.move(to: -330) == 480)
        #expect(drag.move(to: 180) == 0)
        #expect(drag.move(to: 160) == 20)
    }

    @Test("Mouse release projects remaining momentum and clamps at both day edges")
    func mouseDragGlide() {
        var drag = TimelinePointerDrag(initialOffset: 200, maximumOffset: 500)
        #expect(drag.move(to: -80) == 280)
        #expect(drag.glideTarget(predictedTranslation: -80) == 280)
        #expect(drag.glideTarget(predictedTranslation: -145) == 345)
        #expect(drag.glideTarget(predictedTranslation: -380) == 500)
        #expect(drag.move(to: 90) == 110)
        #expect(drag.glideTarget(predictedTranslation: 240) == 0)
    }

    @Test("Mouse movement needs to reach the drag recognizer threshold")
    func mouseDragThreshold() {
        #expect(!TimelinePointerDrag.reachesThreshold(horizontal: 0, vertical: 0))
        #expect(!TimelinePointerDrag.reachesThreshold(horizontal: 2, vertical: 2))
        #expect(TimelinePointerDrag.reachesThreshold(horizontal: -5, vertical: 0))
        #expect(TimelinePointerDrag.reachesThreshold(horizontal: 3, vertical: 4))
    }
}
