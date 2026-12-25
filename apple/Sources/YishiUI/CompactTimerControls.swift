import SwiftUI
import YishiCore

@MainActor
enum CompactTimerStyle {
    static func accent(for engine: PomodoroEngine, at now: Date) -> Color {
        YishiPalette.timerAccent(for: engine.timerAccent(at: now))
    }

    static func readout(for engine: PomodoroEngine, at now: Date, fallback: String? = nil) -> Text {
        if engine.effectivePhase(at: now) == .breakOver {
            return fallback.map { Text(verbatim: $0) } ?? Text("Break over", bundle: .module)
        }
        if let interval = engine.wallClockCountdown(at: now) {
            return Text(timerInterval: interval, countsDown: true)
        }
        return Text(verbatim: fallback ?? engine.displayTimeText(at: now))
    }

    /// Paused digits dim in light only. On dark glass terracotta measured as low as 2.8:1 at full strength, so dimming
    /// there would cost too much contrast.
    static func countdownOpacity(for phase: PomodoroPhase, in colorScheme: ColorScheme) -> Double {
        phase == .paused && colorScheme == .light ? 0.75 : 1
    }

    /// The mark on the row whose timer is presented.
    static func status(for phase: PomodoroPhase) -> Text {
        phase == .paused ? Text("Paused", bundle: .module) : Text("In progress", bundle: .module)
    }

    static func accessibilityValue(for engine: PomodoroEngine, at now: Date) -> String {
        let time = engine.displayTimeText(at: now)
        return switch engine.effectivePhase(at: now) {
        case .breakOver: String(localized: "Break over", bundle: .module)
        case .paused: String(localized: "Paused. \(time)", bundle: .module)
        case .ready, .focusing, .overrun, .breakTime: time
        }
    }
}

/// The live countdown in a running row and in the tab bar accessory. In light it dims while paused.
struct CompactTimerCountdown: View {
    let engine: PomodoroEngine
    let now: Date

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let accent = CompactTimerStyle.accent(for: engine, at: now)
        CompactTimerStyle.readout(for: engine, at: now)
            .monospacedDigit()
            .foregroundStyle(accent)
            .animation(YishiPalette.timerAccentAnimation, value: accent)
            .opacity(CompactTimerStyle.countdownOpacity(for: engine.effectivePhase(at: now), in: colorScheme))
            .fixedSize()
    }
}

#if os(macOS)
/// The running row's countdown. Clicking it opens the timer page, which owns pause and stop.
private struct RunningCountdownButton: View {
    let engine: PomodoroEngine
    let identifier: String
    let action: () -> Void

    @ScaledMetric(relativeTo: .caption) private var labelHeight = RowPlayButton.labelSize

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let now = engine.currentDate
            ZStack(alignment: .trailing) {
                // Reserve the width of an hour-long readout, so the row keeps its layout when the hour passes.
                capsule { Text(verbatim: "0:00:00").monospacedDigit() }
                    .hidden()
                capsule { CompactTimerCountdown(engine: engine, now: now) }
                    .accessibilityLabel(Text("Open timer", bundle: .module))
                    .accessibilityValue(CompactTimerStyle.accessibilityValue(for: engine, at: now))
                    .accessibilityIdentifier(identifier)
            }
            .font(.callout.weight(.semibold))
            .fixedSize()
        }
    }

    private func capsule(@ViewBuilder label: () -> some View) -> some View {
        Button(action: action) {
            label().frame(height: labelHeight)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        // The app tint would fill the glass. Only the digits carry the accent.
        .tint(nil as Color?)
    }
}

struct CompactTimerToggle: View {
    let engine: PomodoroEngine
    let paused: Bool
    let accent: Color
    let accessibilityLabel: Text

    var body: some View {
        Button {
            if paused { engine.resumeFocus() } else { engine.pauseFocus() }
        } label: {
            Image(systemName: paused ? "play.fill" : "pause.fill")
                .font(.caption.weight(.semibold))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.circle)
        .tint(accent)
        .animation(YishiPalette.timerAccentAnimation, value: accent)
        .accessibilityLabel(accessibilityLabel)
    }
}
#endif

struct InProgressMark: View {
    static let titleSpacing: CGFloat = 5
    let engine: PomodoroEngine
    let now: Date

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            CompactTimerStyle.status(for: engine.effectivePhase(at: now))
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(CompactTimerStyle.accent(for: engine, at: now))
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
            RunningCountdownButton(engine: engine, identifier: identifier, action: onOpen)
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
