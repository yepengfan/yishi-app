import SwiftUI
import WidgetKit
import YishiCore
import YishiUI

struct FocusDayStripView: View {
    let strip: FocusDayStrip
    let height: CGFloat
    let usesColor: Bool

    // A 25-minute block is about 3 points wide in the small widget, so an outline needs a floor to stay open.
    private static let runningMinimumWidth: CGFloat = 4.5
    private static let blockGap: CGFloat = 0.5
    private static let nowWidth: CGFloat = 1.5

    var body: some View {
        VStack(spacing: 3) {
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Rectangle().fill(.primary.opacity(usesColor ? 0.07 : 0.15))
                    ForEach(strip.blocks) { block($0, stripWidth: width) }
                        .widgetAccentable()
                    if let now = strip.now {
                        Rectangle()
                            .fill(.primary.opacity(0.55))
                            .frame(width: Self.nowWidth)
                            .offset(x: nowOffset(now, stripWidth: width))
                    }
                }
                .clipShape(.rect(cornerRadius: 6))
            }
            .frame(height: height)
            ticks
        }
        .accessibilityHidden(true)
    }

    private func blockWidth(_ block: FocusDayStrip.Block, stripWidth: CGFloat) -> CGFloat {
        max(block.isRunning ? Self.runningMinimumWidth : 1, (block.end - block.start) * stripWidth - Self.blockGap)
    }

    /// Keeps the line on the running block's trailing edge while that block is still at its minimum width.
    private func nowOffset(_ now: Double, stripWidth: CGFloat) -> CGFloat {
        let runningEnd = strip.blocks.last(where: \.isRunning).map {
            $0.start * stripWidth + blockWidth($0, stripWidth: stripWidth)
        }
        return min(stripWidth - Self.nowWidth, max(0, now * stripWidth - Self.nowWidth / 2, runningEnd ?? 0))
    }

    private func block(_ block: FocusDayStrip.Block, stripWidth: CGFloat) -> some View {
        let width = blockWidth(block, stripWidth: stripWidth)
        let regular = block.overrunStart.map { ($0 - block.start) / (block.end - block.start) } ?? 1
        let shape = RoundedRectangle(cornerRadius: 2.5)
        return HStack(spacing: 0) {
            Rectangle()
                .fill(usesColor ? YishiPalette.focus : .primary)
                .frame(width: width * regular)
            Rectangle()
                .fill(usesColor ? YishiPalette.overrun : .primary.opacity(0.5))
        }
        .frame(width: width)
        .mask {
            if block.isRunning {
                shape.strokeBorder(lineWidth: 1.25)
            } else {
                shape
            }
        }
        .offset(x: min(block.start * stripWidth, stripWidth - width))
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
