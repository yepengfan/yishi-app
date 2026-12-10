import Foundation
import Testing
@testable import YishiCore

struct RibbonScrollLayoutTests {
    @Test
    func returnButtonChangesOnlyWhenRibbonSettles() {
        for wasVisible in [false, true] {
            for isAway in [false, true] {
                #expect(DayTimelineEngine.returnButtonVisibility(
                    wasVisible: wasVisible,
                    isAway: isAway,
                    isSettled: false
                ) == wasVisible)
                #expect(DayTimelineEngine.returnButtonVisibility(
                    wasVisible: wasVisible,
                    isAway: isAway,
                    isSettled: true
                ) == isAway)
            }
        }
    }

    @Test
    func controlsCanResizeViewportWithoutMovingItsScrollOffset() {
        let start = Date(timeIntervalSince1970: 1_765_171_200)
        let bounds = start...start.addingTimeInterval(18 * 3600)
        let anchor = start.addingTimeInterval(4550)
        let wide = DayTimelineEngine.RibbonScrollLayout(viewportWidth: 605, bounds: bounds)
        let narrow = DayTimelineEngine.RibbonScrollLayout(viewportWidth: 554, bounds: bounds, projectionWidth: 605)

        #expect(narrow.offset(for: anchor) == wide.offset(for: anchor))
        #expect(narrow.date(atOffset: wide.offset(for: anchor)) == wide.date(atOffset: wide.offset(for: anchor)))
        #expect(narrow.anchorX < wide.anchorX)
    }

    @Test(arguments: [376.0, 605.0, 747.0, 900.0])
    func ribbonOffsetRoundTripsAbsoluteTimeAcrossWidths(width: Double) {
        let start = Date(timeIntervalSince1970: 1_765_171_200)
        let bounds = start...start.addingTimeInterval(18 * 3600)
        let oldLayout = DayTimelineEngine.RibbonScrollLayout(viewportWidth: 605, bounds: bounds)
        let resizedLayout = DayTimelineEngine.RibbonScrollLayout(viewportWidth: width, bounds: bounds)

        for anchor in [start, start.addingTimeInterval(4550), bounds.upperBound] {
            let oldDate = oldLayout.date(atOffset: oldLayout.offset(for: anchor))
            let newDate = resizedLayout.date(atOffset: resizedLayout.offset(for: oldDate))
            #expect(abs(newDate.timeIntervalSince(anchor)) < 0.001)
        }
    }
}
