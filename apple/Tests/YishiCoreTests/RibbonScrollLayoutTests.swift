import Foundation
import Testing
@testable import YishiCore

struct RibbonScrollLayoutTests {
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
