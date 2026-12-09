import SwiftUI
import YishiCore

/// Band 3 floating Liquid Glass readout capsule positioned strictly 8pt below the ribbon bar.
/// Shows leading tinted duration chip, single-line tabular status text (numbers first),
/// and a trailing `回 Now` or `收起` pill while expanded.
struct CalendarRibbonReadoutCapsule: View {
    let inspectStart: Date
    let durationSeconds: TimeInterval
    let evaluation: LoupeWindowEvaluation
    let isExpanded: Bool
    let isNearNow: Bool
    let glassNamespace: Namespace.ID
    let glassID: RibbonGlassID
    let onReturnToNow: () -> Void
    let onCollapse: () -> Void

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

            if isExpanded {
                trailingActionButton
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

    private var isConflict: Bool {
        if case .conflict = evaluation {
            return true
        }
        return false
    }

    @ViewBuilder
    private var trailingActionButton: some View {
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
            .accessibilityLabel("回到现在并收起时间轴")
        } else {
            Button(action: onCollapse) {
                Text("收起")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(YishiPalette.subtleFill, in: Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityLabel("收起时间轴")
        }
    }
}
