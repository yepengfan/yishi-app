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
                let accessibilityReadout = Text(verbatim: ring.accessibilitySummary(locale: locale))
                CompactTimerControls(engine: engine, now: now, identifier: "mini-timer-open",
                                     toggleIdentifier: "mini-timer-toggle", onOpen: onOpen,
                                     accessibilityReadout: accessibilityReadout) {
                    CompactTimerRing(state: ring, size: size)
                        .accessibilityHidden(true)
                }
                .font(inline ? .subheadline.weight(.medium) : .body.weight(.medium))
                .padding(.leading, inline ? 6 : 8)
                .padding(.trailing, 4)
            }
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
