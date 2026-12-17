import SwiftUI
import YishiCore

@MainActor
enum CompactTimerStyle {
    static func accent(for engine: PomodoroEngine, at now: Date) -> Color {
        YishiPalette.timerAccent(for: engine.timerAccent(at: now))
    }
}

struct CompactTimerControls<Leading: View>: View {
    let engine: PomodoroEngine
    let now: Date
    let identifier: String
    let toggleIdentifier: String
    let onOpen: () -> Void
    @ViewBuilder let leading: () -> Leading

    private var phase: PomodoroPhase { engine.effectivePhase(at: now) }
    private var paused: Bool { phase == .paused }
    private var accent: Color { CompactTimerStyle.accent(for: engine, at: now) }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onOpen) {
                HStack(spacing: 8) {
                    leading()
                    readout
                        .monospacedDigit()
                        .foregroundStyle(accent)
                        .animation(YishiPalette.timerAccentAnimation, value: accent)
                        .fixedSize()
                    #if os(iOS)
                    Spacer(minLength: 0)
                    #endif
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Open timer", bundle: .module))
            .accessibilityValue(phase == .breakOver
                ? Text("Break over", bundle: .module) : Text(verbatim: engine.displayTimeText(at: now)))
            .accessibilityIdentifier(identifier)

            if phase == .focusing || phase == .paused || phase == .overrun {
                toggle
            }
        }
    }

    private var readout: Text {
        if phase == .breakOver {
            Text("Break over", bundle: .module)
        } else if let interval = engine.wallClockCountdown(at: now) {
            Text(timerInterval: interval, countsDown: true)
        } else {
            Text(verbatim: engine.displayTimeText(at: now))
        }
    }

    private var toggle: some View {
        Button {
            if paused { engine.resumeFocus() } else { engine.pauseFocus() }
        } label: {
            Image(systemName: paused ? "play.fill" : "pause.fill")
                .font(.caption.weight(.semibold))
                #if os(macOS)
                .frame(width: 24, height: 24)
                #else
                .frame(width: 40, height: 32)
                #endif
                .contentShape(Rectangle())
        }
        #if os(macOS)
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.circle)
        .tint(accent)
        #else
        .buttonStyle(.borderless)
        .tint(accent)
        #endif
        .animation(YishiPalette.timerAccentAnimation, value: accent)
        .accessibilityLabel(paused ? Text("Resume", bundle: .module) : Text("Pause", bundle: .module))
        .accessibilityIdentifier(toggleIdentifier)
    }
}

struct InProgressMark: View {
    static let titleSpacing: CGFloat = 5
    let accent: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text("In progress", bundle: .module)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(accent)
    }
}

struct TimerRowButton: View {
    let engine: PomodoroEngine
    let target: TimerTarget
    let title: String
    let identifier: String
    var isNextTask = false
    let onOpen: () -> Void

    #if os(iOS)
    @Environment(\.timerZoomNamespace) private var timerZoomNamespace
    #endif

    var body: some View {
        if engine.presentedTimerTarget == target {
            #if os(macOS)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                CompactTimerControls(
                    engine: engine, now: engine.currentDate, identifier: identifier,
                    toggleIdentifier: "\(identifier)-toggle", onOpen: onOpen
                ) { EmptyView() }
                .font(.callout.weight(.semibold))
                .fixedSize()
            }
            #endif
        } else {
            #if os(iOS)
            if let timerZoomNamespace {
                playButton.matchedTransitionSource(id: TimerZoomSource.row(target), in: timerZoomNamespace)
            } else {
                playButton
            }
            #else
            playButton
            #endif
        }
    }

    private var playButton: some View {
        RowPlayButton(label: Text("Open timer for \(title)", bundle: .module), isProminent: isNextTask, action: onOpen)
            .tint(nil as Color?)
            .fixedSize()
            .accessibilityIdentifier(identifier)
    }
}
