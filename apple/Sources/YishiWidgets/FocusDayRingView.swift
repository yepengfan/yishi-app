import SwiftUI
import WidgetKit
import YishiCore
import YishiUI

/// The day strip bent into an open ring. `Gauge` has one value and no segments, so this trims circles instead.
struct FocusDayRingView: View {
    let strip: FocusDayStrip
    let usesColor: Bool

    private static let width: CGFloat = 6
    private static let outlineWidth: CGFloat = 1.2
    /// The opening is at the bottom, like in the system's open gauges.
    private static let sweep = 0.75

    var body: some View {
        GeometryReader { geometry in
            let inset = Self.width / 2 + 1
            let length = 2 * Double.pi * max(1, min(geometry.size.width, geometry.size.height) / 2 - inset) * Self.sweep
            let drawing = strip.drawing(length: length)
            ZStack {
                arc(0, length, of: length)
                    .stroke(.primary.opacity(0.2), style: StrokeStyle(lineWidth: Self.width, lineCap: .round))
                ForEach(drawing.segments) { segment($0, length: length) }
                    .widgetAccentable()
                if let now = drawing.now, !now.endsRunningBlock {
                    arc(now.start, now.start + FocusDayStrip.Drawing.nowLength, of: length)
                        .stroke(.primary.opacity(0.6), lineWidth: Self.width)
                }
            }
            .padding(inset)
            .rotationEffect(.degrees(135))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func arc(_ start: Double, _ end: Double, of length: Double) -> some Shape {
        Circle().trim(from: start / length * Self.sweep, to: end / length * Self.sweep)
    }

    @ViewBuilder
    private func segment(_ segment: FocusDayStrip.Drawing.Segment, length: Double) -> some View {
        let regular = usesColor ? YishiPalette.focus : .primary
        let overtime = usesColor ? YishiPalette.overrun : .primary.opacity(0.5)
        let overtimeStart = segment.start + segment.regularLength
        if segment.isRunning {
            // The outline's line lies inside the segment, so the block keeps its size.
            let line = Self.outlineWidth
            arc(segment.start + line / 2, segment.end - line / 2, of: length)
                .stroke(style: StrokeStyle(lineWidth: Self.width - line))
                .stroke(regular, style: StrokeStyle(lineWidth: line, lineJoin: .round))
        } else {
            arc(segment.start, overtimeStart, of: length)
                .stroke(regular, lineWidth: Self.width)
            if overtimeStart < segment.end {
                arc(overtimeStart, segment.end, of: length)
                    .stroke(overtime, lineWidth: Self.width)
            }
        }
    }
}
