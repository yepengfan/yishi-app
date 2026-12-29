import SwiftUI
import YishiCore

/// Tasks whose dots would lie on top of each other on the one-line radar.
struct PlanningRadarLineGroup: Identifiable {
    /// In list order, so the first one leads.
    let evaluations: [PlannedTaskEvaluation]
    let x: Double
    var id: UUID? { evaluations.first?.id }

    private struct Dot {
        let evaluation: PlannedTaskEvaluation
        let rank: Int
        let x: Double
    }

    static func groups(_ evaluations: [PlannedTaskEvaluation], width: Double, spacing: Double) -> [Self] {
        let padding = width * PlanningEngine.radarHorizontalPaddingRatio
        let dots = evaluations.enumerated().map { rank, evaluation in
            let x = PlanningEngine.projectedX(for: evaluation.radarX, width: width, paddingX: padding)
            return Dot(evaluation: evaluation, rank: rank, x: x)
        }.sorted { ($0.x, $0.rank) < ($1.x, $1.rank) }
        var clusters: [[Dot]] = []
        for dot in dots {
            // An urgent task never shares a dot with one that has time to spare.
            if let last = clusters.last?.last, dot.x - last.x < spacing, dot.evaluation.isUrgent == last.evaluation.isUrgent {
                clusters[clusters.count - 1].append(dot)
            } else {
                clusters.append([dot])
            }
        }
        return clusters.map { cluster in
            Self(
                evaluations: cluster.sorted { $0.rank < $1.rank }.map(\.evaluation),
                x: cluster.reduce(0) { $0 + $1.x } / Double(cluster.count)
            )
        }
    }
}

#if os(iOS)
/// The radar above the list. On iPhone it starts as one line, and the device remembers whether it is open.
struct PlanningPhoneRadar<Full: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("planning.radarExpanded") private var isExpanded = false

    let evaluations: [PlannedTaskEvaluation]
    let nextTaskID: UUID?
    let onCollapse: () -> Void
    @ViewBuilder let full: (_ collapse: (() -> Void)?) -> Full

    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    var body: some View {
        if !isPhone {
            full(nil)
        } else if isExpanded {
            full {
                onCollapse()
                setExpanded(false)
            }
        } else {
            PlanningRadarLineView(evaluations: evaluations, nextTaskID: nextTaskID) { setExpanded(true) }
        }
    }

    private func setExpanded(_ expanded: Bool) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) { isExpanded = expanded }
    }
}
#endif

/// The radar on iPhone until a tap opens it: only the time axis, with every task on one line.
struct PlanningRadarLineView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption2) private var textScale = 1.0

    let evaluations: [PlannedTaskEvaluation]
    let nextTaskID: UUID?
    let onExpand: () -> Void

    /// Dots grow with the text up to the size at which a number still fits the line.
    private var scale: CGFloat { min(textScale, 1.6) }
    private var trackHeight: CGFloat { 30 * scale }

    var body: some View {
        Button(action: onExpand) {
            content
                .padding(.vertical, 9)
                .padding(.leading, 14)
                .padding(.trailing, 10)
                .background(YishiPalette.cardSurface, in: .rect(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(YishiPalette.hairline, lineWidth: 1)
                }
                .contentShape(.rect(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(PlanningFormatting.radarLineSummary(evaluations))
        .accessibilityHint(Text("Show Radar", bundle: .module))
        .accessibilityIdentifier("planning-radar-line")
        .accessibilityAction(.default, onExpand)
    }

    @ViewBuilder
    private var content: some View {
        let urgent = cue(isUrgent: true)
        let onTrack = cue(isUrgent: false)
        let chevron = Image(systemName: "chevron.down")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 6) {
                HStack {
                    urgent
                    Spacer(minLength: 8)
                    onTrack
                    chevron
                }
                track
            }
        } else {
            HStack(spacing: 10) {
                urgent
                track
                onTrack
                chevron
            }
        }
    }

    private func cue(isUrgent: Bool) -> some View {
        Text(PlanningFormatting.urgencyLabel(isUrgent: isUrgent))
            .font(.footnote.weight(.semibold))
            .foregroundStyle(isUrgent ? YishiPalette.quadrantQ1Accent : YishiPalette.quadrantQ2Accent)
            .lineLimit(1)
            .fixedSize()
    }

    private var track: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let guardX = PlanningEngine.projectedX(
                for: PlanningEngine.guardLineX, width: width,
                paddingX: width * PlanningEngine.radarHorizontalPaddingRatio
            )
            ZStack(alignment: .topLeading) {
                HStack(spacing: 2) {
                    Rectangle().fill(YishiPalette.quadrantQ1Fill).frame(width: max(0, guardX - 1))
                    Rectangle().fill(YishiPalette.quadrantQ2Fill)
                }
                .clipShape(.capsule)
                ForEach(PlanningRadarLineGroup.groups(evaluations, width: width, spacing: 18 * scale)) { group in
                    dot(group).position(x: group.x, y: proxy.size.height / 2)
                }
            }
        }
        .frame(height: trackHeight)
    }

    private func dot(_ group: PlanningRadarLineGroup) -> some View {
        let isNext = group.evaluations.contains { $0.id == nextTaskID }
        let quadrant = group.evaluations.first?.quadrant ?? .q4
        let color = isNext ? YishiPalette.quadrantQ1Accent : YishiPalette.quadrantAccent(for: quadrant)
        let count = group.evaluations.count
        let diameter: CGFloat = (count > 1 ? 17 : isNext ? 12 : 10.5) * scale
        return ZStack {
            if isNext {
                Circle()
                    .fill(YishiPalette.quadrantQ1Accent.opacity(0.22))
                    .frame(width: diameter + 9 * scale, height: diameter + 9 * scale)
            }
            if count > 1 {
                Circle().fill(YishiPalette.cardSurface)
                    .overlay { Circle().strokeBorder(color, lineWidth: 1.6 * scale) }
                    .overlay {
                        Text(verbatim: count > 99 ? "99" : "\(count)")
                            .font(.system(size: (count > 9 ? 8.5 : 10.5) * scale, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(color)
                    }
                    .frame(width: diameter, height: diameter)
            } else {
                Circle()
                    .fill(isNext ? color : YishiPalette.quadrantDot(for: quadrant))
                    .frame(width: diameter, height: diameter)
            }
        }
    }
}
