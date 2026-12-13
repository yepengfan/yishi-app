import SwiftUI
import YishiCore

struct MiniTimerBar: View {
    let engine: PomodoroEngine
    let onOpen: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            if let title = engine.activeSession?.taskTitle ?? engine.breakContext?.taskTitle {
                let now = engine.currentDate
                let phase = engine.effectivePhase(at: now)
                let paused = phase == .paused
                let overrun = phase == .overrun || (paused && engine.overrunSeconds(at: now) > 0)
                let isBreak = phase == .breakTime || phase == .breakOver
                let color = overrun || isBreak ? YishiPalette.overrun : YishiPalette.focus
                let time = phase == .breakOver
                    ? String(localized: "Break over", bundle: .module) : engine.displayTimeText(at: now)
                HStack(spacing: 4) {
                    Button(action: onOpen) {
                        HStack(spacing: 9) {
                            progressRing(at: now, overrun: overrun, isBreak: isBreak)
                            Text(title)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(time)
                                .monospacedDigit()
                                .foregroundStyle(color)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Open timer for \(title)", bundle: .module))
                    .accessibilityValue(time)
                    .accessibilityIdentifier("mini-timer-open")

                    if !isBreak {
                        Button {
                            if paused { engine.resumeFocus() } else { engine.pauseFocus() }
                        } label: {
                            Image(systemName: paused ? "play.fill" : "pause.fill")
                                .frame(width: 30, height: 30)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(paused
                            ? String(localized: "Resume", bundle: .module)
                            : String(localized: "Pause", bundle: .module))
                        .accessibilityIdentifier("mini-timer-toggle")
                    }
                }
                .font(.subheadline)
                .padding(.leading, 10)
                .padding(.trailing, 5)
                #if os(macOS)
                .frame(maxWidth: 260)
                #endif
            }
        }
    }

    private func progressRing(at now: Date, overrun: Bool, isBreak: Bool) -> some View {
        ZStack {
            Circle().stroke(YishiPalette.focusTrack, lineWidth: 2)
            Circle().trim(from: 0, to: overrun ? 1 : engine.ringProgress(at: now))
                .stroke(isBreak ? YishiPalette.overrun : YishiPalette.focus, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            if overrun {
                Circle().trim(from: 0, to: engine.overrunProgress(at: now))
                    .stroke(YishiPalette.overrun, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
        .rotationEffect(.degrees(-90))
        .frame(width: 17, height: 17)
        .accessibilityHidden(true)
    }
}

struct RowPlayButton: View {
    static let defaultLabelSize: CGFloat = 24

    let label: Text
    var isProminent = false
    let action: () -> Void

    @ScaledMetric(relativeTo: .caption) private var labelSize = RowPlayButton.defaultLabelSize

    var body: some View {
        if isProminent {
            button.buttonStyle(.glassProminent).tint(YishiPalette.focus)
        } else {
            button.buttonStyle(.glass).tint(nil as Color?)
        }
    }

    private var button: some View {
        Button(action: action) {
            Image(systemName: "play.fill")
                .font(.caption.weight(.semibold))
                .foregroundColor(isProminent ? nil : YishiPalette.focus)
                .frame(width: labelSize, height: labelSize)
        }
        .buttonBorderShape(.circle)
        .accessibilityLabel(label)
    }
}

/// Keeps the play button and live readout in the same trailing column.
struct TimerRowButton: View {
    let engine: PomodoroEngine
    let target: TimerTarget
    let title: String
    var isNextTask = false
    let onOpen: () -> Void

    @ScaledMetric(relativeTo: .caption) private var labelHeight = RowPlayButton.defaultLabelSize

    var body: some View {
        ZStack(alignment: .trailing) {
            // Reserve room for a long overrun before the session starts.
            countdownButton(TimerFormatter.formatOverrun(overrunSeconds: 359_999), overrun: false)
                .hidden()
                .accessibilityHidden(true)
                .allowsHitTesting(false)

            if engine.activeTimerTarget == target, let session = engine.activeSession {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let now = engine.currentDate
                    countdownButton(
                        engine.displayTimeText(at: now),
                        overrun: engine.elapsedFocusSeconds(at: now) >= session.plannedSeconds
                    )
                }
            } else {
                RowPlayButton(
                    label: Text("Open timer for \(title)", bundle: .module), isProminent: isNextTask, action: onOpen
                )
            }
        }
        // An inherited tint colors even regular glass surfaces on macOS.
        .tint(nil as Color?)
        .fixedSize()
    }

    private func countdownButton(_ time: String, overrun: Bool) -> some View {
        Button(action: onOpen) {
            Text(time)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(overrun ? YishiPalette.overrun : .primary)
                .fixedSize()
                .padding(.horizontal, 6)
                .frame(minHeight: labelHeight)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .accessibilityLabel(Text("Open timer for \(title)", bundle: .module))
        .accessibilityValue(time)
    }
}
