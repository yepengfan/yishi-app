import SwiftUI
import YishiCore
import YishiUI

/// Single-row Lock Screen / StandBy Live Activity banner anchored by a 44pt hollow circular progress ring.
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
        HStack(alignment: .center, spacing: 12) {
            FocusLiveProgressRing(snapshot: snapshot, isStale: isStale, size: 44)

            VStack(alignment: .leading, spacing: 6) {
                Text(snapshot.taskTitle)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                switch effectiveMode {
                case .breakTime:
                    Text("Break", bundle: .module).font(.caption).foregroundStyle(.secondary)
                case .breakOver:
                    Text("Break over", bundle: .module).font(.caption).foregroundStyle(.secondary)
                default:
                    FocusLiveEffortPipsRow(pips: snapshot.effortPips, isOverrunStyle: isOverrunStyle, maxVisible: 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            FocusLiveTimerText(
                snapshot: snapshot,
                isStale: isStale,
                font: .system(size: 30, weight: .light),
                isCompact: false,
                focusColor: .primary
            )
            .frame(width: 88, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        switch effectiveMode {
        case .focusing:
            return String(localized: "\(snapshot.taskTitle), Focusing", bundle: .module)
        case .paused:
            return snapshot.isPausedInOverrun
                ? String(localized: "\(snapshot.taskTitle), Flow overrun paused, \(snapshot.formattedPausedTime)", bundle: .module)
                : String(localized: "\(snapshot.taskTitle), Paused, \(snapshot.formattedPausedTime)", bundle: .module)
        case .overrun:
            return String(localized: "\(snapshot.taskTitle), Flow overrun", bundle: .module)
        case .breakTime:
            return String(localized: "\(snapshot.taskTitle), Break", bundle: .module)
        case .breakOver:
            return String(localized: "\(snapshot.taskTitle), Break over", bundle: .module)
        }
    }
}

/// Hollow circular progress ring mirroring the main app's Apple Clock ring with two-lap overrun semantics.
public struct FocusLiveProgressRing: View {
    private let snapshot: FocusLiveActivitySnapshot
    private let isStale: Bool
    private let size: CGFloat

    public init(
        snapshot: FocusLiveActivitySnapshot,
        isStale: Bool = false,
        size: CGFloat = 44
    ) {
        self.snapshot = snapshot
        self.isStale = isStale
        self.size = size
    }

    private var effectiveMode: FocusLiveActivitySnapshot.Mode {
        snapshot.effectiveMode(isStale: isStale)
    }

    private var strokeWidth: CGFloat {
        max(3.5, size * 0.09)
    }

    public var body: some View {
        ZStack {
            switch effectiveMode {
            case .focusing, .breakTime:
                let isBreak = effectiveMode == .breakTime
                ProgressView(
                    timerInterval: isBreak ? snapshot.breakInterval : snapshot.startedAt...snapshot.plannedEndAt,
                    countsDown: true
                ) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.circular)
                .labelsHidden()
                .tint(isBreak ? YishiPalette.overrun : YishiPalette.focus)

            case .breakOver:
                Image(systemName: "cup.and.saucer")
                    .foregroundStyle(YishiPalette.overrun)

            case .overrun:
                Circle()
                    .stroke(YishiPalette.focus, lineWidth: strokeWidth)
                    .padding(strokeWidth / 2)

                ProgressView(
                    timerInterval: snapshot.plannedEndAt...snapshot.overrunLapEndAt,
                    countsDown: false
                ) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.circular)
                .labelsHidden()
                .tint(YishiPalette.overrun)

            case .paused:
                pausedRing
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var pausedRing: some View {
        if snapshot.isPausedInOverrun {
            Circle()
                .stroke(YishiPalette.focus, lineWidth: strokeWidth)
                .padding(strokeWidth / 2)
            Circle()
                .trim(from: 0, to: snapshot.pausedProgress)
                .stroke(
                    YishiPalette.overrun,
                    style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .padding(strokeWidth / 2)
        } else {
            Circle()
                .stroke(YishiPalette.focusTrack, lineWidth: strokeWidth)
                .padding(strokeWidth / 2)
            Circle()
                .trim(from: 0, to: snapshot.pausedProgress)
                .stroke(
                    YishiPalette.focus.opacity(0.65),
                    style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .padding(strokeWidth / 2)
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
        switch effectiveMode {
        case .paused: "pause.fill"
        case .breakTime, .breakOver: "cup.and.saucer"
        case .focusing, .overrun: "timer"
        }
    }

    private var symbolColor: Color {
        switch effectiveMode {
        case .focusing:
            return YishiPalette.focus
        case .overrun, .breakTime, .breakOver:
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
            return String(localized: "Focusing", bundle: .module)
        case .paused:
            return String(localized: "Paused", bundle: .module)
        case .overrun:
            return String(localized: "Flow overrun", bundle: .module)
        case .breakTime:
            return String(localized: "Break", bundle: .module)
        case .breakOver:
            return String(localized: "Break over", bundle: .module)
        }
    }
}

/// Expanded Dynamic Island bottom header with full-width single-line task title and effort pips.
public struct FocusDynamicIslandExpandedHeaderView: View {
    private let snapshot: FocusLiveActivitySnapshot
    private let isStale: Bool

    public init(snapshot: FocusLiveActivitySnapshot, isStale: Bool = false) {
        self.snapshot = snapshot
        self.isStale = isStale
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(snapshot.taskTitle)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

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
    private let focusColor: Color

    public init(
        snapshot: FocusLiveActivitySnapshot,
        isStale: Bool = false,
        font: Font = .caption.weight(.semibold),
        isCompact: Bool = true,
        focusColor: Color = YishiPalette.focus
    ) {
        self.snapshot = snapshot
        self.isStale = isStale
        self.font = font
        self.isCompact = isCompact
        self.focusColor = focusColor
    }

    private var effectiveMode: FocusLiveActivitySnapshot.Mode {
        snapshot.effectiveMode(isStale: isStale)
    }

    public var body: some View {
        Group {
            switch effectiveMode {
            case .focusing:
                Text(timerInterval: snapshot.startedAt...snapshot.plannedEndAt, countsDown: true)
                    .foregroundStyle(focusColor)

            case .overrun:
                Text(timerInterval: snapshot.plannedEndAt...Date.distantFuture, countsDown: false)
                    .foregroundStyle(YishiPalette.overrun)

            case .paused:
                pausedTimerContent
            case .breakTime:
                Text(timerInterval: snapshot.breakInterval, countsDown: true)
                    .foregroundStyle(YishiPalette.overrun)
            case .breakOver:
                Image(systemName: "play.fill")
                    .accessibilityLabel(Text("Break over", bundle: .module))
                    .foregroundStyle(YishiPalette.overrun)
            }
        }
        .font(font)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .multilineTextAlignment(.trailing)
    }

    @ViewBuilder
    private var pausedTimerContent: some View {
        let tintColor: Color = snapshot.isPausedInOverrun ? YishiPalette.overrun : .secondary
        if isCompact {
            Text(snapshot.formattedPausedTime)
                .foregroundStyle(tintColor)
        } else {
            HStack(spacing: 5) {
                Image(systemName: "pause.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(snapshot.formattedPausedTime)
                    .foregroundStyle(tintColor)
            }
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
                    .font(.system(size: 6.5, weight: .semibold))
                    .foregroundStyle(pipColor(for: pip.kind))
            }
            if hasOverflow {
                Image(systemName: "ellipsis")
                    .font(.system(size: 6.5, weight: .semibold))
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
