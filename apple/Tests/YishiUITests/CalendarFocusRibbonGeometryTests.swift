import CoreGraphics
import Testing
@testable import YishiCore
@testable import YishiUI

@MainActor
@Suite("CalendarFocusRibbonGeometry")
struct CalendarFocusRibbonGeometryTests {
    @Test("The glass container spacing reaches between the controls and stays below the ribbon gap")
    func glassContainerSpacingStaysBelowSiblingGaps() {
        let rowSpacing = CalendarFocusRibbonView.rowSpacing
        let glassContainerSpacing = CalendarFocusRibbonView.glassContainerSpacing

        #expect(rowSpacing == 10)
        #expect(CalendarFocusRibbonView.buttonSpacing < glassContainerSpacing)
        #expect(glassContainerSpacing < rowSpacing)
    }

    @Test("Zero-modal scrollable capsule ribbon keeps micro-ruler and track strictly non-overlapping")
    func zeroModalScrollRibbonMaintainsCleanTrackBands() {
        let rulerBandHeight = CalendarFocusRibbonView.rulerBandHeight
        let trackTopY = CalendarFocusRibbonView.trackTopY
        let trackBottomY = trackTopY + CalendarFocusRibbonView.trackHeight
        let ribbonHeight = CalendarFocusRibbonView.ribbonHeight

        #expect(ribbonHeight == 46)
        #expect(rulerBandHeight < trackTopY)
        #expect(trackBottomY < ribbonHeight)
    }

    @Test("Meeting hatch clears the ticks and the info line fits inside the annular band")
    func dialArtworkClearance() {
        let meetingInnerRadius = FocusDialArtwork.meetingRadius - FocusDialArtwork.meetingWidth / 2
        let meetingOuterRadius = FocusDialArtwork.meetingRadius + FocusDialArtwork.meetingWidth / 2

        #expect(meetingInnerRadius > FocusDialArtwork.tickRadius)
        #expect(meetingOuterRadius <= FocusDialArtwork.size / 2)

        let radius = FocusDialArtwork.bandInnerRadius
        let infoBottom = 44.0
        let innerChordWidth = 2 * (radius * radius - infoBottom * infoBottom).squareRoot()
        #expect(FocusDialArtwork.infoWidth <= innerChordWidth)
    }

    #if os(macOS)
    @Test("Focus dial accepts arrow keys with AppKit's numeric keypad flag")
    func dialAcceptsArrowKeyModifiers() {
        #expect(FocusDialView.acceptsArrowModifiers([]))
        #expect(FocusDialView.acceptsArrowModifiers(.numericPad))
        #expect(FocusDialView.acceptsArrowModifiers([.capsLock, .numericPad]))
        #expect(!FocusDialView.acceptsArrowModifiers([.numericPad, .command]))
    }
    #endif
}
