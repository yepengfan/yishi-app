import SwiftUI
import YishiCore

public struct TaskEffortDots: View {
    let pips: [EffortPip]
    let ink: Color
    let activeInk: Color
    let remainingInk: Color
    let diameter: CGFloat
    let spacing: CGFloat
    let limit: Int
    let hasMore: Bool

    public init(
        pips: [EffortPip], ink: Color = YishiPalette.focus, activeInk: Color = YishiPalette.focus,
        remainingInk: Color = YishiPalette.taskEffortRemainingInk, diameter: CGFloat = 12,
        spacing: CGFloat = 6, limit: Int = 8, hasMore: Bool = false
    ) {
        self.pips = pips
        self.ink = ink
        self.activeInk = activeInk
        self.remainingInk = remainingInk
        self.diameter = diameter
        self.spacing = spacing
        self.limit = limit
        self.hasMore = hasMore
    }

    public var body: some View {
        HStack(spacing: spacing) {
            ForEach(pips.prefix(limit)) { pip in
                dot(pip).frame(width: diameter, height: diameter)
            }
            if hasMore || pips.count > limit {
                Image(systemName: "ellipsis")
                    .font(.system(size: diameter, weight: .semibold))
                    .foregroundStyle(remainingInk)
            }
        }
    }

    /// The dots of a task with a session. A task without one shows its estimate instead.
    init?(started pips: [EffortPip], activeInk: Color = YishiPalette.focus, diameter: CGFloat = 12, spacing: CGFloat = 6) {
        guard pips.hasStarted else { return nil }
        self.init(pips: pips, activeInk: activeInk, diameter: diameter, spacing: spacing)
    }

    public var effortAccessibilityValue: Text { effortAccessibilityValue(includingInProgress: true) }

    /// Pass `false` where a visible "In progress" mark already says it, so VoiceOver reads it once.
    func effortAccessibilityValue(includingInProgress: Bool) -> Text {
        var completed = 0
        var remaining = 0
        var partialSeconds: TimeInterval = 0
        for pip in pips {
            switch pip.kind {
            case .completed: completed += 1
            case .partial(let seconds): partialSeconds += seconds
            case .remaining: remaining += 1
            case .active: break
            }
        }
        return Self.effortAccessibilityValue(
            completed: completed, partialSeconds: partialSeconds, remaining: remaining,
            isInProgress: includingInProgress && hasActivePip
        )
    }

    public static func effortAccessibilityValue(
        completed: Int, partialSeconds: TimeInterval, remaining: Int, isInProgress: Bool
    ) -> Text {
        let minutes = Int(partialSeconds / 60)
        let completedText = String(localized: "\(completed) completed blocks", bundle: .module)
        let partialText = String(localized: "\(minutes) partial minutes", bundle: .module)
        let remainingText = String(localized: "\(remaining) remaining blocks", bundle: .module)
        let summary = Text("\(completedText), \(partialText), \(remainingText)", bundle: .module)
        return includingInProgress(summary, isInProgress: isInProgress)
    }

    private var hasActivePip: Bool {
        pips.contains { $0.kind == .active }
    }

    static func includingInProgress(_ summary: Text, isInProgress: Bool) -> Text {
        guard isInProgress else { return summary }
        return Text("\(summary), \(Text("In progress", bundle: .module))", bundle: .module)
    }

    var accessibleSummary: some View {
        accessibilityRepresentation {
            Text("Task effort", bundle: .module)
                .accessibilityValue(effortAccessibilityValue)
                .accessibilityIdentifier("task-effort-summary")
        }
    }

    @ViewBuilder
    private func dot(_ pip: EffortPip) -> some View {
        let lineWidth = diameter * 0.1
        switch pip.kind {
        case .completed:
            Circle().fill(ink)
        case .partial:
            sectorDot(fraction: pip.partialFillFraction ?? 0, color: ink)
        case .active:
            Circle()
                .strokeBorder(activeInk, lineWidth: lineWidth)
                .accessibilityLabel(Text("In progress", bundle: .module))
        case .remaining:
            let dash = diameter * (1.6 / 12)
            Circle().strokeBorder(remainingInk, style: StrokeStyle(lineWidth: lineWidth, dash: [dash, dash]))
        }
    }

    private func sectorDot(fraction: Double, color: Color) -> some View {
        let lineWidth = diameter * 0.1
        return Circle()
            .strokeBorder(color, lineWidth: lineWidth)
            .overlay {
                EffortSector(fraction: fraction)
                    .fill(color)
                    .padding(lineWidth / 2)
            }
    }
}

struct EffortSector: Shape {
    let fraction: Double

    func path(in rect: CGRect) -> Path {
        guard fraction > 0 else { return Path() }
        if fraction >= 1 { return Circle().path(in: rect) }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        path.move(to: center)
        path.addArc(
            center: center, radius: radius, startAngle: .degrees(-90),
            endAngle: .degrees(-90 + fraction * 360), clockwise: false
        )
        path.closeSubpath()
        return path
    }
}
