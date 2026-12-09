import CoreGraphics
import Testing
@testable import YishiCore
@testable import YishiUI

@MainActor
@Suite("CalendarFocusRibbonGeometry")
struct CalendarFocusRibbonGeometryTests {
    @Test("GlassEffectContainer spacing stays strictly below resting sibling gaps so glass shapes never fuse at rest")
    func glassContainerSpacingStaysBelowSiblingGaps() {
        let readoutGap = CalendarFocusRibbonView.readoutGap
        let rowSpacing = CalendarFocusRibbonView.rowSpacing
        let glassContainerSpacing = CalendarFocusRibbonView.glassContainerSpacing

        #expect(readoutGap == 8)
        #expect(rowSpacing == 10)
        #expect(glassContainerSpacing > 0)
        #expect(glassContainerSpacing < readoutGap)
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

    @Test("Braun dial outer meeting arc clears the primary ring and fits cleanly inside dial frame")
    func braunDialOuterArcClearsMainRing() {
        let mainOuterRadius = (AppleClockRingView.ringSize + AppleClockRingView.lineWidth) / 2.0
        let meetingInnerRadius = (AppleClockRingView.outerArcSize - AppleClockRingView.outerArcLineWidth) / 2.0
        let meetingOuterRadius = (AppleClockRingView.outerArcSize + AppleClockRingView.outerArcLineWidth) / 2.0

        #expect(meetingInnerRadius > mainOuterRadius)
        #expect(meetingOuterRadius <= AppleClockRingView.dialFrameSize / 2.0)

        let innerRingRadius = (AppleClockRingView.ringSize - AppleClockRingView.lineWidth) / 2.0
        let statusBottomOffsetFromCenter = (AppleClockRingView.dialFrameSize / 2.0)
            - AppleClockRingView.readyControlsBottomPadding
        let innerChordWidth = 2.0 * (innerRingRadius * innerRingRadius
            - statusBottomOffsetFromCenter * statusBottomOffsetFromCenter).squareRoot()
        #expect(AppleClockRingView.readyStatusMaxWidth <= innerChordWidth - 16)
    }

    @Test("Dial idle boundary status formatter formats clear buffer, exact alignment, and conflict concisely")
    func dialBoundaryStatusFormatting() {
        let clear = DialMeetingBoundarySnapshot(
            selectedMinutes: 25,
            meetingArcs: [],
            nearestBoundaryMinute: 35,
            nearestMeetingTitle: "产品架构评审会",
            collidingMeetingTitle: nil,
            overlapMinutes: 0,
            bufferMinutesBeforeMeeting: 10
        )
        #expect(CalendarRibbonFormatter.dialBoundaryStatusText(for: clear) == "距日程余 10m")

        let aligned = DialMeetingBoundarySnapshot(
            selectedMinutes: 35,
            meetingArcs: [],
            nearestBoundaryMinute: 35,
            nearestMeetingTitle: "产品架构评审会",
            collidingMeetingTitle: nil,
            overlapMinutes: 0,
            bufferMinutesBeforeMeeting: 0
        )
        #expect(CalendarRibbonFormatter.dialBoundaryStatusText(for: aligned) == "贴合日程边界")

        let colliding = DialMeetingBoundarySnapshot(
            selectedMinutes: 45,
            meetingArcs: [],
            nearestBoundaryMinute: 35,
            nearestMeetingTitle: "产品架构评审会",
            collidingMeetingTitle: "产品架构评审会",
            overlapMinutes: 10,
            bufferMinutesBeforeMeeting: nil
        )
        #expect(CalendarRibbonFormatter.dialBoundaryStatusText(for: colliding) == "撞会 10m · 产品架构评审会")
    }
}
