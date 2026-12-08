import SwiftUI
import YishiCore

/// Pure Apple Clock circular progress ring with two-lap slate-blue-over-terracotta flow overrun.
public struct AppleClockRingView: View {
    private let timeText: String
    private let progress: Double
    private let overrunProgress: Double
    private let phase: PomodoroPhase
    private let selectedPreset: FocusPreset
    private let onSelectPreset: (FocusPreset) -> Void

    private let ringSize: CGFloat = 248
    private let lineWidth: CGFloat = 10

    public init(
        timeText: String,
        progress: Double,
        overrunProgress: Double,
        phase: PomodoroPhase,
        selectedPreset: FocusPreset,
        onSelectPreset: @escaping (FocusPreset) -> Void
    ) {
        self.timeText = timeText
        self.progress = progress
        self.overrunProgress = overrunProgress
        self.phase = phase
        self.selectedPreset = selectedPreset
        self.onSelectPreset = onSelectPreset
    }

    private var isOverrunStyle: Bool {
        phase == .overrun || overrunProgress > 0
    }

    private var clampedProgress: Double {
        max(0, min(1, progress))
    }

    private var clampedOverrunProgress: Double {
        max(0, min(1, overrunProgress))
    }

    private var numeralFontSize: CGFloat {
        timeText.count > 5 ? 44 : 56
    }

    public var body: some View {
        ZStack {
            ringLayers

            Text(timeText)
                .font(.system(size: numeralFontSize, weight: .light, design: .default))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .contentTransition(.numericText())
                .minimumScaleFactor(0.8)
                .lineLimit(1)
        }
        .overlay(alignment: .bottom) {
            if phase == .ready {
                presetMenuPill
                    .padding(.bottom, 34)
                    .transition(.opacity)
            }
        }
        .frame(width: ringSize, height: ringSize)
        .animation(.easeInOut(duration: 0.25), value: phase == .ready)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(timeText)
    }

    @ViewBuilder
    private var ringLayers: some View {
        if isOverrunStyle {
            Circle()
                .stroke(YishiPalette.focus, style: StrokeStyle(lineWidth: lineWidth))

            if clampedOverrunProgress > 0 {
                Circle()
                    .trim(from: 0, to: clampedOverrunProgress)
                    .stroke(
                        YishiPalette.overrun,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.35), value: clampedOverrunProgress)
            }
        } else {
            let trackColor: Color = phase == .breakTime ? Color.secondary.opacity(0.16) : YishiPalette.focusTrack
            let accentColor: Color = phase == .breakTime ? .secondary : YishiPalette.focus

            Circle()
                .stroke(trackColor, style: StrokeStyle(lineWidth: lineWidth))

            Circle()
                .trim(from: 0, to: clampedProgress)
                .stroke(
                    accentColor,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.35), value: clampedProgress)
        }
    }

    private var presetMenuPill: some View {
        Menu {
            ForEach(FocusPreset.allCases) { preset in
                Button {
                    onSelectPreset(preset)
                } label: {
                    if preset == selectedPreset {
                        Label(preset.label, systemImage: "checkmark")
                    } else {
                        Text(preset.label)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(selectedPreset.label)
                    .font(.footnote.weight(.medium).monospacedDigit())
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.06), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Focus duration")
        .accessibilityValue(selectedPreset.label)
    }

    private var accessibilityLabel: String {
        switch phase {
        case .ready:
            return "Ready timer"
        case .focusing:
            return "Focusing timer"
        case .paused:
            return "Paused timer"
        case .overrun:
            return "Flow overrun timer"
        case .breakTime:
            return "Break timer"
        }
    }
}
