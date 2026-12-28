import SwiftUI
import WidgetKit
import YishiCore
import YishiUI

struct FocusDayStripView: View {
    let strip: FocusDayStrip
    let height: CGFloat
    let usesColor: Bool

    var body: some View {
        VStack(spacing: 3) {
            GeometryReader { geometry in
                let drawing = strip.drawing(length: geometry.size.width)
                ZStack(alignment: .leading) {
                    Rectangle().fill(.primary.opacity(usesColor ? 0.07 : 0.15))
                    ForEach(drawing.segments, content: block)
                        .widgetAccentable()
                    if let now = drawing.now {
                        Rectangle()
                            .fill(.primary.opacity(0.55))
                            .frame(width: FocusDayStrip.Drawing.nowLength)
                            .offset(x: now.start)
                    }
                }
                .clipShape(.rect(cornerRadius: 6))
            }
            .frame(height: height)
            ticks
        }
        .accessibilityHidden(true)
    }

    private func block(_ block: FocusDayStrip.Drawing.Segment) -> some View {
        let shape = RoundedRectangle(cornerRadius: 2.5)
        return HStack(spacing: 0) {
            Rectangle()
                .fill(usesColor ? YishiPalette.focus : .primary)
                .frame(width: block.regularLength)
            Rectangle()
                .fill(usesColor ? YishiPalette.overrun : .primary.opacity(0.5))
        }
        .frame(width: block.length)
        .mask {
            if block.isRunning {
                shape.strokeBorder(lineWidth: 1.25)
            } else {
                shape
            }
        }
        .offset(x: block.start)
    }

    private var ticks: some View {
        // The hidden label gives the row its height at every text size.
        Text(verbatim: "0")
            .hidden()
            .frame(maxWidth: .infinity)
            .overlay {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    ZStack(alignment: .topLeading) {
                        ForEach(strip.ticks) { tick in
                            Text(tick.hour, format: .number)
                                .fixedSize()
                                .alignmentGuide(.leading) { label in
                                    -min(max(0, tick.position * width - label.width / 2), width - label.width)
                                }
                        }
                    }
                }
            }
            // Axis labels keep one size, like the strip they measure. Larger ones would overlap.
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }
}
