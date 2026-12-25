import SwiftUI
import YishiCore

struct CompactTimerRingState {
    let fraction: Double
    let accent: FocusTimerAccent
    let remainingSeconds: TimeInterval
    let overtimeSeconds: TimeInterval?
    let phase: PomodoroPhase

    @MainActor
    init(engine: PomodoroEngine, now: Date) {
        phase = engine.effectivePhase(at: now)
        accent = engine.timerAccent(at: now)
        let elapsedOvertime = engine.overrunSeconds(at: now)
        let isOvertime = phase == .overrun || (phase == .paused && elapsedOvertime > 0)
        overtimeSeconds = isOvertime ? elapsedOvertime : nil
        fraction = isOvertime ? engine.overrunProgress(at: now) : engine.ringProgress(at: now)
        switch phase {
        case .ready, .focusing, .paused: remainingSeconds = engine.remainingFocusSeconds(at: now)
        case .breakTime: remainingSeconds = engine.remainingBreakSeconds(at: now)
        case .overrun, .breakOver: remainingSeconds = 0
        }
    }

    var opacity: Double { phase == .paused ? 0.5 : 1 }

    func breathes(reduceMotion: Bool) -> Bool { phase == .breakOver && !reduceMotion }

    func accessibilityValue(locale: Locale) -> String {
        let remaining = durationText(remainingSeconds.rounded(.up), locale: locale)
        guard let overtimeSeconds else { return remaining }
        let overtime = durationText(overtimeSeconds.rounded(.down), locale: locale)
        return String(localized: "\(remaining). Overtime: \(overtime)", bundle: .module, locale: locale)
    }

    func accessibilitySummary(locale: Locale) -> String {
        let value = accessibilityValue(locale: locale)
        if phase == .breakOver {
            return String(localized: "Break over. Remaining time: \(value)", bundle: .module, locale: locale)
        }
        if phase == .paused {
            return String(localized: "Paused. Remaining time: \(value)", bundle: .module, locale: locale)
        }
        return String(localized: "Remaining time: \(value)", bundle: .module, locale: locale)
    }

    private func durationText(_ seconds: TimeInterval, locale: Locale) -> String {
        Duration.seconds(seconds)
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide).locale(locale))
    }
}

struct CompactTimerRing: View {
    let state: CompactTimerRingState
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if state.breathes(reduceMotion: reduceMotion) {
                gauge.phaseAnimator([1.0, 0.55]) { content, opacity in
                    content.opacity(opacity)
                } animation: { _ in
                    .easeInOut(duration: 1.7)
                }
            } else {
                gauge
            }
        }
        .accessibilityLabel(Text("Remaining time", bundle: .module))
        .accessibilityValue(state.accessibilityValue(locale: locale))
        .accessibilityIdentifier("compact-timer-ring")
    }

    private var gauge: some View {
        let color = YishiPalette.timerAccent(for: state.accent)
        return Gauge(value: state.fraction) { EmptyView() }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(color)
            .frame(width: 56, height: 56)
            .scaleEffect(size / 56)
            .frame(width: size, height: size)
            .opacity(state.opacity)
            .animation(reduceMotion ? nil : YishiPalette.timerAccentAnimation, value: color)
    }
}
