import CoreGraphics
import Testing
@testable import YishiUI

struct PlanningRadarCalloutPlacementTests {
    private let bounds = CGRect(x: 0, y: 0, width: 360, height: 176)
    private let calloutSize = CGSize(width: 80, height: 40)
    private let selected = CGPoint(x: 105, y: 90)

    @Test func checksBelowAboveLeftAndRightInOrder() {
        let below = CGPoint(x: 105, y: 128)
        let above = CGPoint(x: 105, y: 52)
        let left = CGPoint(x: 45, y: 90)
        let right = CGPoint(x: 160, y: 90)

        #expect(placement(avoiding: []).frame == CGRect(x: 65, y: 108, width: 80, height: 40))
        #expect(placement(avoiding: [below]).frame == CGRect(x: 65, y: 32, width: 80, height: 40))
        #expect(placement(avoiding: [below, above]).frame == CGRect(x: 7, y: 70, width: 80, height: 40))
        #expect(placement(avoiding: [below, above, left]).frame == CGRect(x: 123, y: 70, width: 80, height: 40))

        let crowded = placement(avoiding: [below, above, left, right])
        #expect(crowded.isFallback)
        #expect(crowded.frame.contains(below))
    }

    @Test func clampsCandidatesInsideThePlot() {
        let placement = PlanningRadarCalloutPlacement.resolve(
            calloutSize: calloutSize, in: bounds, selected: CGPoint(x: 10, y: 20), otherDots: [], dotRadius: 17
        )
        #expect(bounds.contains(placement.frame))
        #expect(placement.frame.minX == bounds.minX)
        #expect(!placement.isFallback)
    }

    private func placement(avoiding otherDots: [CGPoint]) -> PlanningRadarCalloutPlacement {
        PlanningRadarCalloutPlacement.resolve(
            calloutSize: calloutSize, in: bounds, selected: selected, otherDots: otherDots, dotRadius: 17
        )
    }
}
