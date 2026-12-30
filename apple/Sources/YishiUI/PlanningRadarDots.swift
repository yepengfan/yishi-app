import SwiftUI
import YishiCore

/// What VoiceOver says for a dot. A modifier of its own, because the texts stay the same while the dots move.
struct PlanningRadarDotDescription: ViewModifier {
    let title: String
    let quadrant: EisenhowerQuadrant
    let minutes: Int
    let usesImportanceMenu: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityLabel(String(localized: "Radar point: \(title)", bundle: .module))
            .accessibilityValue(
                Text(
                    "\(PlanningFormatting.priorityLabel(for: quadrant)), \(PlanningFormatting.durationLabel(minutes: minutes))",
                    bundle: .module
                )
            )
            .accessibilityHint(usesImportanceMenu
                ? Text("Tap to show in list · Touch and hold for importance", bundle: .module)
                : Text("Tap to show in list · Drag vertically to set importance", bundle: .module))
    }
}

/// A dot of the closed iPhone radar that stands for several tasks, ringed and with their number.
struct PlanningRadarLineDot: View {
    static let halo: CGFloat = 9

    let group: PlanningRadarLineGroup
    let nextTaskID: UUID?
    let scale: CGFloat

    static func diameter(count: Int, isNext: Bool) -> CGFloat { count > 1 ? 17 : isNext ? 12 : 10.5 }

    var body: some View {
        let isNext = group.evaluations.contains { $0.id == nextTaskID }
        let color = isNext
            ? YishiPalette.quadrantQ1Accent
            : YishiPalette.quadrantAccent(for: group.evaluations.first?.quadrant ?? .q4)
        let count = group.evaluations.count
        let diameter = Self.diameter(count: count, isNext: isNext) * scale
        ZStack {
            if isNext {
                Circle()
                    .fill(YishiPalette.quadrantQ1Accent.opacity(0.22))
                    .frame(width: diameter + Self.halo * scale, height: diameter + Self.halo * scale)
            }
            Circle().fill(YishiPalette.cardSurface)
                .overlay { Circle().strokeBorder(color, lineWidth: 1.6 * scale) }
                .overlay {
                    Text(verbatim: count > 99 ? "99" : "\(count)")
                        .font(.system(size: (count > 9 ? 8.5 : 10.5) * scale, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(color)
                }
                .frame(width: diameter, height: diameter)
        }
    }
}
