import SwiftUI
import YishiCore

/// The day as one bar with a playhead. It has no system counterpart: `Slider` has no segments under its track.
struct DayReplayTimeline: View {
    private static let height: CGFloat = 26

    let replay: DayReplay
    let minute: Double
    let clockText: String
    let onSeek: (Double) -> Void
    let onStep: (Int) -> Void

    var body: some View {
        VStack(spacing: 6) {
            bar
            ticks
        }
    }

    private var bar: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                segments(width: width)
                Capsule()
                    .fill(Color.primary)
                    .frame(width: 3, height: Self.height + 10)
                    .background { Capsule().fill(YishiPalette.canvasBackground).padding(-2) }
                    .offset(x: position(minute, in: width) - 1.5)
            }
            .frame(height: Self.height)
            .contentShape(Rectangle().inset(by: -9))
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                onSeek(Double(value.location.x / max(width, 1)) * replay.length)
            })
        }
        .frame(height: Self.height)
        // Time runs left to right here, as on the clock and the Schedule strip.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel(Text("Time", bundle: .module))
        .accessibilityValue(clockText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(1)
            case .decrement: onStep(-1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("replay-timeline")
    }

    private func position(_ minute: Double, in width: CGFloat) -> CGFloat { width * minute / replay.length }

    private func segments(width: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Color.primary.opacity(0.07)
            ForEach(replay.spans.filter { $0.kind != .rest }, id: \.range.lowerBound) { span in
                let start = position(span.range.lowerBound, in: width), end = position(span.range.upperBound, in: width)
                // A hairline keeps back-to-back focus sessions apart.
                Self.fill(span.kind)
                    .frame(width: max(1, end - start - (span.kind == .focus ? 1 : 0)))
                    .offset(x: start)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private static func fill(_ kind: DayReplay.Kind) -> Color {
        switch kind {
        case .focus: YishiPalette.focus
        case .overtime: YishiPalette.overrun
        case .meeting: Color.primary.opacity(0.3)
        case .sleep: Color.primary.opacity(0.11)
        case .rest: Color.clear
        }
    }

    private var ticks: some View {
        let labelWidth: CGFloat = 60
        return Text(verbatim: " ")
            .frame(maxWidth: .infinity)
            .overlay {
                GeometryReader { geometry in
                    ForEach(Array(zip(replay.ticks, [0, 6, 12, 18, 24]).enumerated()), id: \.offset) { index, tick in
                        // The first and last labels stay inside the bar's ends, the others center on their hour.
                        let isFirst = index == 0, isLast = index == replay.ticks.count - 1
                        let shift = isFirst ? 0 : isLast ? labelWidth : labelWidth / 2
                        Text(tick.1, format: .number)
                            .frame(width: labelWidth, alignment: isFirst ? .leading : isLast ? .trailing : .center)
                            .offset(x: position(tick.0, in: geometry.size.width) - shift)
                    }
                }
            }
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
    }
}
