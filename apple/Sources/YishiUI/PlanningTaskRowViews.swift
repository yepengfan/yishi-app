import SwiftUI
import YishiCore

/// Hero card representing the `Next #1` task in the anti-slip ranked list.
struct PlanningNextHeroRow: View {
    let evaluation: PlannedTaskEvaluation
    let pips: [EffortPip]
    let isSelected: Bool
    let now: Date
    let onTap: () -> Void
    let onComplete: () -> Void
    let onLaunchFocus: () -> Void

    var body: some View {
        let ddlText = PlanningFormatting.deadlineLabel(for: evaluation.task.deadline, relativeTo: now)
        let durText = PlanningFormatting.durationLabel(minutes: evaluation.estimate.activeEstimateMinutes)

        HStack(spacing: 10) {
            Button(action: onComplete) {
                Image(systemName: "circle")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("标记完成 \(evaluation.task.title)")

            VStack(alignment: .leading, spacing: 5) {
                Text(PlanningFormatting.nextKicker(for: evaluation))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(YishiPalette.focus)

                Text(evaluation.task.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    EffortPipsStrip(pips: pips)
                    Text("\(ddlText) · \(durText)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onLaunchFocus) {
                Image(systemName: "play.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 18, height: 18)
                    .padding(4)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .tint(YishiPalette.focus)
            .accessibilityLabel("开始专注 \(evaluation.task.title)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(YishiPalette.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isSelected ? YishiPalette.focus : YishiPalette.focusTrack, lineWidth: 1.5)
        )
        .shadow(
            color: isSelected ? YishiPalette.focusTrack : Color.clear,
            radius: isSelected ? 4 : 0
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture(perform: onTap)
    }
}

/// Restrained standard row for ranked tasks below `Next #1`.
struct PlanningStandardTaskRow: View {
    let evaluation: PlannedTaskEvaluation
    let isSelected: Bool
    let now: Date
    let onTap: () -> Void
    let onComplete: () -> Void
    let onLaunchFocus: () -> Void

    var body: some View {
        let ddlText = PlanningFormatting.deadlineLabel(for: evaluation.task.deadline, relativeTo: now)
        let durText = PlanningFormatting.durationLabel(minutes: evaluation.estimate.activeEstimateMinutes)
        let borderColor: Color = isSelected
            ? YishiPalette.quadrantAccent(for: evaluation.quadrant)
            : YishiPalette.hairline

        HStack(spacing: 10) {
            Button(action: onComplete) {
                Image(systemName: "circle")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("标记完成 \(evaluation.task.title)")

            VStack(alignment: .leading, spacing: 3) {
                Text(evaluation.task.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Text(evaluation.quadrant.rawValue)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(quadrantColor(evaluation.quadrant))
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(ddlText)
                        .foregroundStyle(.secondary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(durText)
                        .foregroundStyle(.secondary)
                }
                .font(.caption2.monospacedDigit())
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            compactPlayButton
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(YishiPalette.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(borderColor, lineWidth: isSelected ? 1.5 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .onTapGesture(perform: onTap)
    }

    @ViewBuilder
    private var compactPlayButton: some View {
        if isSelected {
            Button(action: onLaunchFocus) {
                Image(systemName: "play.fill")
                    .font(.caption.weight(.semibold))
                    .frame(width: 16, height: 16)
                    .padding(4)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .tint(YishiPalette.focus)
            .accessibilityLabel("开始专注 \(evaluation.task.title)")
        } else {
            Button(action: onLaunchFocus) {
                Image(systemName: "play.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 30, height: 30)
                    .background(YishiPalette.subtleFill, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("开始专注 \(evaluation.task.title)")
        }
    }

    private func quadrantColor(_ quadrant: EisenhowerQuadrant) -> Color {
        YishiPalette.quadrantAccent(for: quadrant)
    }
}

private struct EffortPipsStrip: View {
    let pips: [EffortPip]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(pips.prefix(8)) { pip in
                Image(systemName: pip.kind == .remaining ? "circle.dashed" : "circle.fill")
                    .font(.system(size: 7, weight: .semibold))
                    .foregroundStyle(pipColor(for: pip.kind))
            }
            if pips.count > 8 {
                Image(systemName: "ellipsis")
                    .font(.system(size: 7, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func pipColor(for kind: EffortPip.Kind) -> Color {
        switch kind {
        case .completed: .primary
        case .active: YishiPalette.focus
        case .remaining: .secondary.opacity(0.6)
        }
    }
}
