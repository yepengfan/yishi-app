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
                #if os(iOS)
                let color = YishiPalette.timerAccent(for: engine.timerAccent(at: now))
                #else
                let color = overrun || isBreak ? YishiPalette.overrun : YishiPalette.focus
                #endif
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
                                #if os(iOS)
                                .animation(YishiPalette.timerAccentAnimation, value: color)
                                #endif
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
                        #if os(iOS)
                        .buttonStyle(.borderless)
                        .tint(color)
                        .animation(YishiPalette.timerAccentAnimation, value: color)
                        #else
                        .buttonStyle(.plain)
                        #endif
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
    struct Timing {
        let progress: Double
        let animates: Bool
    }

    let label: Text
    var isProminent = false
    var timing: Timing?
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var labelSize = 24.0

    var body: some View {
        Group {
            if isProminent {
                button.buttonStyle(.glassProminent).tint(YishiPalette.focus)
            } else {
                button.buttonStyle(.glass).tint(nil as Color?)
            }
        }
        .overlay {
            if let timing {
                GeometryReader { bounds in
                    // Fit the accessory style's intrinsic ring inside the platform's glass button.
                    let diameter = min(bounds.size.width, bounds.size.height)
                    Gauge(value: timing.progress) { EmptyView() }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(YishiPalette.focus)
                        .frame(width: 60, height: 60)
                        .scaleEffect(diameter / 60)
                        .position(x: bounds.size.width / 2, y: bounds.size.height / 2)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private var button: some View {
        Button(action: action) {
            Image(systemName: timing == nil ? "play.fill" : "waveform")
                .font(.caption.weight(.semibold))
                .foregroundColor(isProminent ? nil : YishiPalette.focus)
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: timing?.animates == true && !reduceMotion)
                .frame(width: labelSize, height: labelSize)
        }
        .buttonBorderShape(.circle)
        .accessibilityLabel(label)
        .accessibilityActions {
            if timing != nil {
                Button(action: action) { Text("Open timer", bundle: .module) }
            }
        }
    }
}

struct TimerRowButton: View {
    let engine: PomodoroEngine
    let target: TimerTarget
    let title: String
    var isNextTask = false
    let onOpen: () -> Void

    #if os(iOS)
    @Environment(\.timerZoomNamespace) private var timerZoomNamespace
    #endif

    @ViewBuilder
    var body: some View {
        #if os(iOS)
        if let timerZoomNamespace {
            rowButton.matchedTransitionSource(id: TimerZoomSource.row(target), in: timerZoomNamespace)
        } else {
            rowButton
        }
        #else
        rowButton
        #endif
    }

    private var rowButton: some View {
        Group {
            if engine.activeTimerTarget == target {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let now = engine.currentDate
                    let phase = engine.effectivePhase(at: now)
                    let minutes = Int(ceil(engine.remainingFocusSeconds(at: now) / 60))
                    RowPlayButton(
                        label: timingLabel(paused: phase == .paused, minutes: minutes),
                        timing: .init(
                            progress: minutes > 0 ? engine.ringProgress(at: now) : 0,
                            animates: phase == .focusing || phase == .overrun
                        ),
                        action: onOpen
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

    private func timingLabel(paused: Bool, minutes: Int) -> Text {
        if paused {
            Text("\(title), paused, \(minutes) minutes left", bundle: .module)
        } else if minutes == 0 {
            Text("\(title), timing, over planned time", bundle: .module)
        } else {
            Text("\(title), timing, \(minutes) minutes left", bundle: .module)
        }
    }
}
