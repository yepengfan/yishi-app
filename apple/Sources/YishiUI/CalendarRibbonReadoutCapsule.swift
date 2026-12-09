import SwiftUI
import YishiCore

/// Floating Liquid Glass readout capsule positioned strictly 8pt below the scrollable ribbon.
/// Hidden when resting at `Now` with no collision; appears automatically when scrolled away
/// from `Now` OR colliding with a busy meeting, with numbers-first tabular formatting and
/// a compact `回 Now` action pill whenever scrolled away from `Now`.
struct CalendarRibbonReadoutCapsule: View {
    let inspectStart: Date
    let durationSeconds: TimeInterval
    let evaluation: LoupeWindowEvaluation
    let isNearNow: Bool
    let glassNamespace: Namespace.ID
    let glassID: RibbonGlassID
    let onReturnToNow: () -> Void

    private var plannedMinutes: Int {
        max(1, Int((durationSeconds / 60.0).rounded()))
    }

    private var readoutText: String {
        CalendarRibbonFormatter.readoutText(
            start: inspectStart,
            durationSeconds: durationSeconds,
            evaluation: evaluation
        )
    }

    private var accentColor: Color {
        switch evaluation {
        case .free:
            return YishiPalette.quadrantQ2Accent
        case .conflict:
            return YishiPalette.focus
        case .past:
            return .secondary
        }
    }

    private var chipBackground: Color {
        switch evaluation {
        case .free:
            return YishiPalette.freeSlotFill
        case .conflict:
            return YishiPalette.conflictFill
        case .past:
            return YishiPalette.caliperNeutralFill
        }
    }

    private var isConflict: Bool {
        if case .conflict = evaluation {
            return true
        }
        return false
    }

    var body: some View {
        HStack(spacing: 8) {
            Text("\(plannedMinutes)m")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(accentColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(chipBackground, in: Capsule())
                .fixedSize()

            Text(readoutText)
                .font(.caption.monospacedDigit())
                .foregroundStyle(isConflict ? YishiPalette.focus : .primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(1)

            if !isNearNow {
                Button(action: onReturnToNow) {
                    Text("回 Now")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(YishiPalette.focus)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(YishiPalette.conflictFill, in: Capsule())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityLabel("回到现在")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .glassEffect(.regular, in: Capsule())
        .glassEffectID(glassID, in: glassNamespace)
        .glassEffectTransition(.materialize)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(readoutText)
    }
}
