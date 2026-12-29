import SwiftUI
import YishiCore

struct PlanningRadarCalloutPlacement {
    private static let dotClearance: CGFloat = 1

    let frame: CGRect
    let isFallback: Bool

    static func minimumPlotHeight(
        estimatedCalloutHeight: CGFloat, measuredCalloutHeight: CGFloat, dotRadius: CGFloat
    ) -> CGFloat {
        2 * (max(estimatedCalloutHeight, measuredCalloutHeight) + dotRadius + dotClearance)
    }

    static func resolve(
        calloutSize: CGSize, in bounds: CGRect, selected: CGPoint, otherDots: [CGPoint], dotRadius: CGFloat
    ) -> Self {
        let gap = dotRadius + dotClearance
        let width = calloutSize.width
        let height = calloutSize.height
        let origins = [
            CGPoint(x: selected.x - width / 2, y: selected.y + gap),
            CGPoint(x: selected.x - width / 2, y: selected.y - gap - height),
            CGPoint(x: selected.x - gap - width, y: selected.y - height / 2),
            CGPoint(x: selected.x + gap, y: selected.y - height / 2),
        ]
        let frames = origins.map { origin in
            CGRect(
                x: max(bounds.minX, min(origin.x, bounds.maxX - width)),
                y: max(bounds.minY, min(origin.y, bounds.maxY - height)),
                width: width, height: height
            )
        }
        let clearOfSelection = frames.filter { !intersects($0, dotAt: selected, radius: dotRadius) }
        if let free = clearOfSelection.first(where: { candidate in
            !otherDots.contains { intersects(candidate, dotAt: $0, radius: dotRadius) }
        }) {
            return Self(frame: free, isFallback: false)
        }
        let fallback = clearOfSelection.first ?? frames[0]
        return Self(frame: fallback, isFallback: true)
    }

    static func intersects(_ frame: CGRect, dotAt center: CGPoint, radius: CGFloat) -> Bool {
        let dx = max(frame.minX - center.x, 0, center.x - frame.maxX)
        let dy = max(frame.minY - center.y, 0, center.y - frame.maxY)
        return dx * dx + dy * dy < radius * radius
    }
}

struct PlanningRadarCallout: View {
    let evaluation: PlannedTaskEvaluation
    /// The importance under the finger while the dot is dragged.
    let importance: Double
    let now: Date
    let width: CGFloat
    let placement: PlanningRadarCalloutPlacement?
    let isPreview: Bool
    let onActivate: () -> Void
    let onMeasure: (CGSize) -> Void

    var body: some View {
        Group {
            if isPreview {
                label
            } else {
                Button(action: onActivate) { label }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("radar-callout-\(evaluation.id)")
            }
        }
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self, of: { $0.size }, action: onMeasure)
        .position(x: placement?.frame.midX ?? 0, y: placement?.frame.midY ?? 0)
        .opacity(placement == nil ? 0 : 1)
        .allowsHitTesting(placement != nil && !isPreview)
        .accessibilityHidden(placement == nil || isPreview)
    }

    private var label: some View {
        let deadline = PlanningFormatting.deadlineLabel(for: evaluation.task, relativeTo: now)
        let duration = PlanningFormatting.durationLabel(minutes: evaluation.estimate.activeEstimateMinutes)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        return Self.lines(
            title: Text(evaluation.task.title),
            metadata: Text(
                "\(PlanningFormatting.importanceTierLabel(for: importance)) · \(duration) · \(deadline)", bundle: .module
            )
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: shape)
        .overlay(shape.stroke(YishiPalette.hairline, lineWidth: 1))
        .shadow(color: Color.primary.opacity(0.08), radius: 8, y: 4)
        .contentShape(shape)
    }

    static var heightProbe: some View {
        lines(title: Text(verbatim: "A"), metadata: Text(verbatim: "A\nA"))
            .fixedSize()
            .hidden()
    }

    private static func lines(title: Text, metadata: Text) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            title
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            metadata
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}
