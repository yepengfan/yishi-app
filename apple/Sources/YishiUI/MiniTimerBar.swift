import SwiftUI
import YishiCore

#if os(iOS)
struct MiniTimerBar: View {
    let engine: PomodoroEngine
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
                Button(action: onOpen) {
                    HStack(spacing: 8) {
                        CompactTimerRing(state: ring, size: size)
                            .accessibilityHidden(true)
                        CompactTimerCountdown(engine: engine, now: now)
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, inline ? 6 : 8)
                    .padding(.trailing, 4)
                    // Fill the accessory, so the whole bar opens the timer.
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .font(inline ? .subheadline.weight(.medium) : .body.weight(.medium))
                .accessibilityLabel(Text("Open timer", bundle: .module))
                .accessibilityValue(Text(verbatim: ring.accessibilitySummary(locale: locale)))
                .accessibilityIdentifier("mini-timer-open")
            }
        }
    }
}
#endif

struct RowPlayButton: View {
    static let labelSize = 24.0

    let label: Text
    var isProminent = false
    let action: () -> Void

    @ScaledMetric(relativeTo: .caption) private var labelSize = Self.labelSize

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
