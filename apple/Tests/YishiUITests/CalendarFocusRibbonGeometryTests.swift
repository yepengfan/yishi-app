import CoreGraphics
import Testing
@testable import YishiUI

@MainActor
@Suite("CalendarFocusRibbonGeometry")
struct CalendarFocusRibbonGeometryTests {
    @Test("GlassEffectContainer spacing stays strictly below resting sibling gaps so glass shapes never fuse at rest")
    func glassContainerSpacingStaysBelowSiblingGaps() {
        let readoutGap = CalendarFocusRibbonView.readoutGap
        let idleRowSpacing = CalendarFocusRibbonView.idleRowSpacing
        let glassContainerSpacing = CalendarFocusRibbonView.glassContainerSpacing

        #expect(readoutGap == 8)
        #expect(idleRowSpacing == 10)
        #expect(glassContainerSpacing > 0)
        #expect(glassContainerSpacing < readoutGap)
        #expect(glassContainerSpacing < idleRowSpacing)
    }

    @Test("Expanded ribbon maintains strict 3-band zero-overlap geometry inside its Liquid Glass container")
    func expandedRibbonMaintainsZeroOverlapBands() {
        let rulerBandHeight = CalendarRibbonExpandedBar.rulerBandHeight
        let barHeight = CalendarRibbonExpandedBar.barHeight
        let cornerRadius = CalendarRibbonExpandedBar.cornerRadius
        let caliperTopY = CalendarRibbonExpandedBar.trackTopY - 2
        let caliperBottomY = caliperTopY + CalendarRibbonExpandedBar.trackHeight + 4

        #expect(rulerBandHeight < caliperTopY)
        #expect(caliperBottomY < barHeight)
        #expect(cornerRadius == 22)
    }
}
