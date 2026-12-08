import SwiftUI
import YishiCore
import YishiUI

/// Lock Screen / StandBy Live Activity banner following the graphic-first Palette D visual constitution.
public struct FocusLiveActivityLockScreenView: View {
    private let snapshot: FocusLiveActivitySnapshot
    private let isStale: Bool

    public init(snapshot: FocusLiveActivitySnapshot, isStale: Bool = false) {
        self.snapshot = snapshot
        self.isStale = isStale
    }

    private var effectiveMode: FocusLiveActivitySnapshot.Mode {
        snapshot.effectiveMode(isStale: isStale)
    }

    private var isOverrunStyle: Bool {
        snapshot.isOverrunStyle(isStale: isStale)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 11) {
                FocusLiveRingBadge(snapshot: snapshot, isStale: isStale)

                VStack(alignment: .leading, spacing: 5) {
                    Text(snapshot.taskTitle)
                        .font(.headline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    FocusLiveEffortPipsRow(
                        pips: snapshot.effortPips,
                        isOverrunStyle: isOverrunStyle,
                        maxVisible: 8
                    )
                }
                .layoutPriority(1)

                Spacer(minLength: 6)

                FocusLiveTimerText(
                    snapshot: snapshot,
                    isStale: isStale,
                    font: .title3.weight(.semibold),
                    isCompact: false
                )
                .fixedSize(horizontal: true, vertical: false)
            }

            FocusLiveProgressBar(snapshot: snapshot, isStale: isStale)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        switch effectiveMode {
        case .focusing:
            return "\(snapshot.taskTitle), Focusing"
        case .paused:
            return snapshot.isPausedInOverrun
                ? "\(snapshot.taskTitle), Flow overrun paused, \(snapshot.formattedPausedTime)"
                : "\(snapshot.taskTitle), Paused, \(snapshot.formattedPausedTime)"
        case .overrun:
            return "\(snapshot.taskTitle), Flow overrun"
        }
    }
}

/// Compact leading / minimal icon for Dynamic Island.
public struct FocusDynamicIslandIconView: View {
    private let snapshot: FocusLiveActivitySnapshot
    private let isStale: Bool

    public init(snapshot: FocusLiveActivitySnapshot, isStale: Bool = false) {
        self.snapshot = snapshot
        self.isStale = isStale
    }

    private var effectiveMode: FocusLiveActivitySnapshot.Mode {
        snapshot.effectiveMode(isStale: isStale)
    }

    private var symbolName: String {
        effectiveMode == .paused ? "pause.fill" : "timer"
    }

    private var symbolColor: Color {
        switch effectiveMode {
        case .focusing:
            return YishiPalette.focus
        case .overrun:
            return YishiPalette.overrun
        case .paused:
            return snapshot.isPausedInOverrun ? YishiPalette.overrun.opacity(0.75) : .secondary
        }
    }

    public var body: some View {
        Image(systemName: symbolName)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(symbolColor)
            .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        switch effectiveMode {
        case .focusing:
            return "Focusing"
        case .paused:
            return "Paused"
        case .overrun:
            return "Flow overrun"
        }
    }
}

/// Expanded Dynamic Island leading header with single-line task title and effort pips.
public struct FocusDynamicIslandExpandedHeaderView: View {
    private let snapshot: FocusLiveActivitySnapshot
    private let isStale: Bool

    public init(snapshot: FocusLiveActivitySnapshot, isStale: Bool = false) {
        self.snapshot = snapshot
        self.isStale = isStale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(snapshot.taskTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)

            FocusLiveEffortPipsRow(
                pips: snapshot.effortPips,
                isOverrunStyle: snapshot.isOverrunStyle(isStale: isStale),
                maxVisible: 8
            )
        }
    }
}

/// Tabular live timer text for Lock Screen, Dynamic Island Compact Trailing, and Expanded Trailing.
/// Never prefixes flow overrun digits with `+`.
public struct FocusLiveTimerText: View {
    private let snapshot: FocusLiveActivitySnapshot
    private let isStale: Bool
    private let font: Font
    private let isCompact: Bool

    public init(
        snapshot: FocusLiveActivitySnapshot,
        isStale: Bool = false,
        font: Font = .caption.weight(.semibold),
        isCompact: Bool = true
    ) {
        self.snapshot = snapshot
        self.isStale = isStale
        self.font = font
        self.isCompact = isCompact
    }

    private var effectiveMode: FocusLiveActivitySnapshot.Mode {
        snapshot.effectiveMode(isStale: isStale)
    }

    public var body: some View {
        Group {
            switch effectiveMode {
            case .focusing:
                Text(timerInterval: snapshot.startedAt...snapshot.plannedEndAt, countsDown: true)
                    .foregroundStyle(YishiPalette.focus)

            case .overrun:
                Text(timerInterval: snapshot.plannedEndAt...Date.distantFuture, countsDown: false)
                    .foregroundStyle(YishiPalette.overrun)

            case .paused:
                pausedTimerContent
            }
        }
        .font(font)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .multilineTextAlignment(.trailing)
    }

    @ViewBuilder
    private var pausedTimerContent: some View {
        let tintColor: Color = snapshot.isPausedInOverrun ? YishiPalette.overrun : .secondary
        if isCompact {
            Text(snapshot.formattedPausedTime)
                .foregroundStyle(tintColor)
        } else {
            HStack(spacing: 4) {
                Image(systemName: "pause.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(snapshot.formattedPausedTime)
                    .foregroundStyle(tintColor)
            }
        }
    }
}

/// Sleek Apple-native progress bar for Lock Screen and Expanded Dynamic Island bottom region.
public struct FocusLiveProgressBar: View {
    private let snapshot: FocusLiveActivitySnapshot
    private let isStale: Bool

    public init(snapshot: FocusLiveActivitySnapshot, isStale: Bool = false) {
        self.snapshot = snapshot
        self.isStale = isStale
    }

    private var effectiveMode: FocusLiveActivitySnapshot.Mode {
        snapshot.effectiveMode(isStale: isStale)
    }

    public var body: some View {
        switch effectiveMode {
        case .focusing:
            ProgressView(
                timerInterval: snapshot.startedAt...snapshot.plannedEndAt,
                countsDown: true
            ) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .labelsHidden()
            .tint(YishiPalette.focus)

        case .overrun:
            ProgressView(
                timerInterval: snapshot.plannedEndAt...snapshot.overrunLapEndAt,
                countsDown: false
            ) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .labelsHidden()
            .tint(YishiPalette.overrun)

        case .paused:
            ProgressView(value: snapshot.pausedProgress)
                .labelsHidden()
                .tint(snapshot.isPausedInOverrun ? YishiPalette.overrun : YishiPalette.focus.opacity(0.6))
        }
    }
}

/// Compact circular ring badge paired with the Lock Screen task title.
private struct FocusLiveRingBadge: View {
    let snapshot: FocusLiveActivitySnapshot
    let isStale: Bool

    private var effectiveMode: FocusLiveActivitySnapshot.Mode {
        snapshot.effectiveMode(isStale: isStale)
    }

    private var isOverrunStyle: Bool {
        snapshot.isOverrunStyle(isStale: isStale)
    }

    var body: some View {
        ZStack {
            if effectiveMode == .overrun {
                Circle()
                    .stroke(YishiPalette.overrun, lineWidth: 2.5)
            } else if isOverrunStyle {
                Circle()
                    .stroke(YishiPalette.focus, lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: snapshot.pausedProgress)
                    .stroke(
                        YishiPalette.overrun,
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            } else {
                Circle()
                    .stroke(YishiPalette.focusTrack, lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: effectiveMode == .paused ? snapshot.pausedProgress : 1.0)
                    .stroke(
                        effectiveMode == .paused ? YishiPalette.focus.opacity(0.65) : YishiPalette.focus,
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }

            Image(systemName: "timer")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(iconColor)
        }
        .frame(width: 34, height: 34)
        .accessibilityHidden(true)
    }

    private var iconColor: Color {
        switch effectiveMode {
        case .focusing:
            return YishiPalette.focus
        case .overrun:
            return YishiPalette.overrun
        case .paused:
            return snapshot.isPausedInOverrun ? YishiPalette.overrun : .secondary
        }
    }
}

/// Compact SF Symbol effort pips row (`circle.fill` / `circle.dashed`).
public struct FocusLiveEffortPipsRow: View {
    private let pips: [EffortPip]
    private let isOverrunStyle: Bool
    private let maxVisible: Int

    public init(pips: [EffortPip], isOverrunStyle: Bool, maxVisible: Int = 8) {
        self.pips = pips
        self.isOverrunStyle = isOverrunStyle
        self.maxVisible = max(1, maxVisible)
    }

    public var body: some View {
        let visiblePips = Array(pips.prefix(maxVisible))
        let hasOverflow = pips.count > visiblePips.count

        HStack(spacing: 4) {
            ForEach(visiblePips) { pip in
                Image(systemName: pip.kind == .remaining ? "circle.dashed" : "circle.fill")
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(pipColor(for: pip.kind))
            }
            if hasOverflow {
                Image(systemName: "ellipsis")
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityHidden(true)
    }

    private func pipColor(for kind: EffortPip.Kind) -> Color {
        switch kind {
        case .completed:
            return .primary
        case .active:
            return isOverrunStyle ? YishiPalette.overrun : YishiPalette.focus
        case .remaining:
            return .secondary.opacity(0.65)
        }
    }
}
