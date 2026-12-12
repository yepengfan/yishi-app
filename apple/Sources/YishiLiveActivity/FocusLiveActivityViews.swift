import SwiftUI
import YishiCore
import YishiUI

public struct FocusLiveActivityCard: View {
    public enum Placement {
        case lockScreen
        case expandedIsland
    }

    private let snapshot: FocusLiveActivitySnapshot
    private let placement: Placement
    @ScaledMetric(relativeTo: .largeTitle) private var timerSize: CGFloat = 46

    public init(snapshot: FocusLiveActivitySnapshot, placement: Placement) {
        self.snapshot = snapshot
        self.placement = placement
    }

    private var isLockScreen: Bool { placement == .lockScreen }
    private var accent: Color { isLockScreen ? .white : snapshot.tint.islandColor }

    public var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(snapshot.mode.label, bundle: .module)
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .textCase(.uppercase)
                    .foregroundStyle(accent.opacity(isLockScreen ? 0.9 : 1))

                Text(snapshot.taskTitle)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)

                FocusLiveTimerText(
                    timer: snapshot.timer,
                    color: accent,
                    font: .system(size: timerSize * (isLockScreen ? 1 : 0.87), weight: .thin)
                )
                .padding(.top, 1)

                detail
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(isLockScreen ? 0.9 : 0.72))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 10) {
                FocusLiveProgressRing(ring: snapshot.ring, color: accent, size: isLockScreen ? 56 : 50)
                    .accessibilityHidden(true)
                FocusLiveEffortPips(pips: snapshot.effortPips, color: accent, onLockScreen: isLockScreen)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, isLockScreen ? 18 : 10)
        .padding(.vertical, isLockScreen ? 14 : 3)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(isLockScreen ? "focus-activity-lock-screen" : "focus-activity-expanded")
    }

    @ViewBuilder
    private var detail: some View {
        switch snapshot.mode {
        case .focusing:
            Text("ends \(endTime)", bundle: .module)
        case .breakTime:
            Text("back at \(endTime)", bundle: .module)
        case .overrun:
            Text("past the preset, still counting", bundle: .module)
        case .breakOver:
            Text("tap to start the next block", bundle: .module)
        case .paused:
            if snapshot.isPausedInOverrun {
                Text("past the preset", bundle: .module)
            }
        }
    }

    private var endTime: Text {
        Text(snapshot.plannedEndAt, style: .time)
    }
}

public struct FocusLiveTimerText: View {
    private let timer: FocusLiveActivitySnapshot.Timer
    private let color: Color
    private let font: Font
    private let alignment: TextAlignment

    public init(
        timer: FocusLiveActivitySnapshot.Timer,
        color: Color,
        font: Font = .caption.weight(.semibold),
        alignment: TextAlignment = .leading
    ) {
        self.timer = timer
        self.color = color
        self.font = font
        self.alignment = alignment
    }

    public var body: some View {
        Group {
            switch timer {
            case .countdown(let interval):
                Text(timerInterval: interval, countsDown: true)
            case .elapsed(let start):
                Text(timerInterval: start...Date.distantFuture, countsDown: false)
            case .fixed(let time):
                Text(verbatim: time)
            }
        }
        .font(font)
        .foregroundStyle(color)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .multilineTextAlignment(alignment)
    }
}

public struct FocusLiveProgressRing: View {
    private let ring: FocusLiveActivitySnapshot.Ring
    private let color: Color
    private let size: CGFloat

    public init(ring: FocusLiveActivitySnapshot.Ring, color: Color, size: CGFloat) {
        self.ring = ring
        self.color = color
        self.size = size
    }

    public var body: some View {
        Group {
            switch ring {
            case .countdown(let interval):
                ProgressView(timerInterval: interval, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.circular)
                .labelsHidden()
                .tint(color)
            case .fixed(let fraction):
                let stroke = size < 24 ? 2.5 : 3.5
                ZStack {
                    Circle().strokeBorder(color.opacity(0.24), lineWidth: stroke)
                    Circle()
                        .trim(from: 0, to: fraction)
                        .stroke(color, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(stroke / 2)
                }
            }
        }
        .frame(width: size, height: size)
    }
}

private struct FocusLiveEffortPips: View {
    let pips: [EffortPip]
    let color: Color
    let onLockScreen: Bool

    var body: some View {
        HStack(spacing: 4) {
            ForEach(pips.prefix(6)) { pip in
                ZStack {
                    if pip.kind == .remaining {
                        Circle().strokeBorder(.white.opacity(0.55))
                    } else {
                        if pip.kind == .active && onLockScreen {
                            Circle().fill(.white.opacity(0.35)).padding(-1.5)
                        }
                        Circle().fill(pip.kind == .active ? color : .white)
                    }
                }
                .frame(width: 6, height: 6)
            }
            if pips.count > 6 {
                Image(systemName: "ellipsis")
                    .font(.system(size: 7, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
        .accessibilityHidden(true)
    }
}

public extension FocusLiveActivitySnapshot.Tint {
    var islandColor: Color {
        switch self {
        case .terracotta: YishiPalette.liveActivityFocusInk
        case .slate: YishiPalette.liveActivitySlateInk
        }
    }

    var backgroundColors: [Color] {
        switch self {
        case .terracotta: YishiPalette.liveActivityFocusGradient
        case .slate: YishiPalette.liveActivitySlateGradient
        }
    }
}

public extension FocusLiveActivitySnapshot.Mode {
    var label: LocalizedStringKey {
        switch self {
        case .focusing: "Focusing"
        case .paused: "Paused"
        case .overrun: "Flow overrun"
        case .breakTime: "Break"
        case .breakOver: "Break over"
        }
    }

    var accessibilityTitle: Text {
        Text(label, bundle: .module)
    }
}
