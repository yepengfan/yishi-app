import SwiftUI
import YishiCore

#if os(iOS)
struct MiniTimerBar: View {
    let engine: PomodoroEngine
    let showsRing: Bool
    let onOpen: () -> Void

    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @Environment(\.locale) private var locale

    var body: some View {
        let inline = placement == .inline
        let size: CGFloat = inline ? 24 : 34
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            if engine.presentedTimerTarget != nil {
                let now = engine.currentDate
                let ring = CompactTimerRingState(engine: engine, now: now)
                let accessibilityReadout = showsRing ? Text(verbatim: ring.accessibilitySummary(locale: locale)) : nil
                CompactTimerControls(engine: engine, now: now, identifier: "mini-timer-open",
                                     toggleIdentifier: "mini-timer-toggle", onOpen: onOpen,
                                     accessibilityReadout: accessibilityReadout) {
                    Group {
                        if showsRing {
                            CompactTimerRing(state: ring, size: size)
                        } else {
                            MiniTimerDial(fraction: ring.fraction, color: YishiPalette.timerAccent(for: ring.accent))
                                .frame(width: size, height: size)
                        }
                    }
                    .accessibilityHidden(true)
                }
                .font(inline ? .subheadline.weight(.medium) : .body.weight(.medium))
                .padding(.leading, inline ? 6 : 8)
                .padding(.trailing, 4)
            }
        }
    }
}

private struct MiniTimerDial: View {
    let fraction: Double
    let color: Color

    var body: some View {
        ZStack(alignment: .top) {
            Circle().strokeBorder(.secondary.opacity(0.25), lineWidth: 1)
            EffortSector(fraction: fraction)
                .fill(color)
                .padding(2)
                .animation(YishiPalette.timerAccentAnimation, value: color)
            MiniTimerPointer()
                .fill(.primary)
                .frame(width: 6, height: 5)
        }
    }
}

private struct MiniTimerPointer: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
#endif

struct RowPlayButton: View {
    let label: Text
    var isProminent = false
    let action: () -> Void

    @ScaledMetric(relativeTo: .caption) private var labelSize = 24.0

    var body: some View {
        Group {
            if isProminent {
                button.buttonStyle(.glassProminent).tint(YishiPalette.focus)
            } else {
                button.buttonStyle(.glass).tint(nil as Color?)
            }
        }
    }

    private var button: some View {
        Button(action: action) {
            Image(systemName: "play.fill")
                .font(.caption.weight(.semibold))
                .foregroundColor(isProminent ? nil : YishiPalette.focus)
                .frame(width: labelSize, height: labelSize)
        }
        .buttonBorderShape(.circle)
        .accessibilityLabel(label)
    }
}
