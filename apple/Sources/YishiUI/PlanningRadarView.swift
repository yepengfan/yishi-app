import SwiftUI
import YishiCore

/// Pure Apple-native 2D label-free quadrant slack radar with its counts below, as iPad and Mac always show it.
struct PlanningRadarView: View {
    let plot: PlanningRadarPlot

    private var isCompact: Bool { plot.isCompact }

    var body: some View {
        VStack(spacing: isCompact ? 6 : 8) {
            plot
            radarFooter
        }
        .padding(isCompact ? 11 : 16)
        .background(
            RoundedRectangle(cornerRadius: isCompact ? 22 : 18, style: .continuous)
                .fill(YishiPalette.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: isCompact ? 22 : 18, style: .continuous)
                .stroke(YishiPalette.hairline, lineWidth: 1)
        )
    }

    private var radarFooter: some View {
        let urgent = urgencyCount(isUrgent: true)
        let onTrack = urgencyCount(isUrgent: false)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                urgent
                Spacer(minLength: 12)
                onTrack
            }
            VStack(alignment: .leading, spacing: 2) {
                urgent
                onTrack
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 4)
    }

    private func urgencyCount(isUrgent: Bool) -> some View {
        Text(PlanningFormatting.urgencyCount(plot.evaluations, isUrgent: isUrgent))
            .font((isCompact ? Font.footnote : .subheadline).weight(.semibold).monospacedDigit())
            .foregroundStyle(isUrgent ? YishiPalette.quadrantQ1Accent : YishiPalette.quadrantQ2Accent)
            .lineLimit(1)
            .fixedSize()
    }
}

#if os(macOS)
struct PlanningRadarDismissShortcut: View {
    let enabled: Bool
    let dismiss: () -> Void

    var body: some View {
        if enabled {
            Button(action: dismiss) { EmptyView() }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityHidden(true)
        }
    }
}
#endif
