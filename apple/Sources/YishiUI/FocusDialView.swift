#if os(macOS)
import AppKit
#endif
import SwiftUI
import YishiCore

struct FocusDialView: View {
    private static let dragInnerRadius: CGFloat = 52

    let engine: PomodoroEngine
    let now: Date
    let accent: Color
    let inspection: RibbonInspection
    let busyEvents: [CalendarEvent]

    @State private var drag: FocusDial.Drag?
    @GestureState private var dragging = false
    @State private var snapFeedback = 0
    #if os(macOS)
    @FocusState private var dialFocused: Bool
    @State private var scrollMinutes: Double?
    #endif

    private var phase: PomodoroPhase { engine.effectivePhase(at: now) }
    private var isReady: Bool { phase == .ready }

    var body: some View {
        Group {
            if isReady {
                dialContent.highPriorityGesture(dialDrag)
            } else {
                dialContent
            }
        }
        .onChange(of: dragging) { _, active in
            if !active { drag = nil }
        }
        #if os(iOS)
        .sensoryFeedback(.alignment, trigger: snapFeedback)
        #elseif os(macOS)
        .background {
            if isReady {
                FocusDialScrollView(onScroll: scroll)
                    .accessibilityHidden(true)
            }
        }
        .focusable(isReady, interactions: .edit)
        .focused($dialFocused)
        .focusEffectDisabled()
        .defaultFocus($dialFocused, true)
        .simultaneousGesture(TapGesture().onEnded {
            if isReady { dialFocused = true }
        })
        .onAppear {
            if isReady { dialFocused = true }
        }
        .onKeyPress(keys: [.upArrow, .rightArrow, .downArrow, .leftArrow], phases: [.down, .repeat]) { press in
            guard isReady, Self.acceptsArrowModifiers(press.modifiers) else { return .ignored }
            step(by: press.key == .upArrow || press.key == .rightArrow ? 1 : -1)
            return .handled
        }
        .onChange(of: isReady) { _, ready in
            if ready { dialFocused = true }
            scrollMinutes = nil
        }
        #endif
    }

    private var dialContent: some View {
        // FocusScreenView supplies the one-second ticks while a session or break is running.
        TimelineView(.animation(paused: !dragging)) { _ in
            dial(at: now)
        }
        .frame(width: FocusDialArtwork.size, height: FocusDialArtwork.size)
        .contentShape(Circle())
    }

    private func dial(at date: Date) -> some View {
        let currentPhase = engine.effectivePhase(at: date)
        let isBreak = currentPhase == .breakTime || currentPhase == .breakOver
        let active = isBreak ? nil : engine.activeSession
        let start = active?.startedAt ?? inspection.start
        let arcs = FocusDial.meetingArcs(start: start, now: active == nil ? start : date, busyEvents: busyEvents)
        let remaining = active.map { $0.plannedSeconds - $0.elapsedActiveSeconds(at: date) }
            ?? (isBreak ? engine.remainingBreakSeconds(at: date) : engine.selectedDurationSeconds)
        let face = FocusDial.Face(remainingSeconds: remaining)
        let meetingRotation = active.map { FocusDial.meetingRotation(sessionStart: $0.startedAt, now: date) } ?? 0
        let info = active == nil
            ? idleInfo(for: currentPhase)
            : FocusDial.runningInfo(now: date, remainingSeconds: remaining, busyEvents: busyEvents)
        return ZStack {
            FocusDialArtwork(
                face: face,
                meetingRotation: meetingRotation,
                arcs: isBreak ? [] : arcs,
                accent: accent
            )
            .accessibilityRepresentation {
                if isReady {
                    let minutes = Binding(
                        get: { Double(engine.selectedDurationMinutes) },
                        set: { step(by: Int($0) - engine.selectedDurationMinutes) }
                    )
                    let limits = Double(PomodoroEngine.minFocusDurationMinutes)...Double(PomodoroEngine.maxFocusDurationMinutes)
                    Slider(value: minutes, in: limits, step: 1) {
                        Text("Focus Duration", bundle: .module)
                    }
                    .accessibilityValue(inspection.infoLine.accessibilityValue(minutes: engine.selectedDurationMinutes))
                    .accessibilityIdentifier("focus-dial")
                } else if currentPhase == .breakOver {
                    Text("Break over", bundle: .module)
                        .accessibilityIdentifier("focus-break-over")
                } else {
                    let value = info.isEmpty ? face.timeText : String(localized: "\(face.timeText), \(info)", bundle: .module)
                    Text(value)
                        .accessibilityLabel(currentPhase == .breakTime
                            ? String(localized: "Break", bundle: .module)
                            : String(localized: "Focus Timer", bundle: .module))
                        .accessibilityValue(value)
                        .accessibilityIdentifier("focus-time")
                }
            }

            VStack(spacing: 3) {
                VStack(spacing: 3) {
                    Text(face.timeText)
                        .font(.system(size: 56, weight: .light))
                        .monospacedDigit()
                        .foregroundStyle(face.isOverrun ? YishiPalette.overrun : .primary)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(info.isEmpty ? " " : info)
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(infoColor(face: face, hasActiveSession: active != nil))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .accessibilityHidden(true)
                if currentPhase == .ready, let minutes = inspection.fittingMinutes {
                    shortenButton(to: minutes)
                }
            }
            .frame(width: FocusDialArtwork.infoWidth)
        }
    }

    /// Ends the timer before the first meeting in the way. Play without this button keeps the length on the dial.
    private func shortenButton(to minutes: Int) -> some View {
        Button {
            #if os(macOS)
            scrollMinutes = nil
            #endif
            setDuration(minutes, snapped: true)
        } label: {
            Text("Shorten to \(minutes) min", bundle: .module)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .tint(YishiPalette.focus)
        // The room inside the ticks is fixed. A long press shows the text large at the accessibility sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityShowsLargeContentViewer()
        .padding(.top, 5)
        .accessibilityIdentifier("focus-shorten")
    }

    private func idleInfo(for phase: PomodoroPhase) -> String {
        if phase == .breakOver { return String(localized: "Break over", bundle: .module) }
        return phase == .ready ? inspection.infoLine.text() : ""
    }

    private func infoColor(face: FocusDial.Face, hasActiveSession: Bool) -> Color {
        if face.isOverrun { return YishiPalette.overrun }
        return hasActiveSession || inspection.infoLine.isConflict ? YishiPalette.focus : .secondary
    }

    private var dialDrag: some Gesture {
        DragGesture(minimumDistance: 4)
            .updating($dragging) { _, active, _ in active = true }
            .onChanged { value in
                let origin = relativePoint(value.startLocation)
                guard hypot(origin.x, origin.y) >= Self.dragInnerRadius else { return }
                let point = relativePoint(value.location)
                guard hypot(point.x, point.y) >= Self.dragInnerRadius else { return }
                #if os(macOS)
                if !dialFocused { dialFocused = true }
                scrollMinutes = nil
                #endif
                var adjustment = drag ?? FocusDial.Drag(
                    startAngle: FocusDial.pointerAngle(x: origin.x, y: origin.y),
                    durationMinutes: engine.selectedDurationMinutes
                )
                let raw = adjustment.move(to: FocusDial.pointerAngle(x: point.x, y: point.y))
                drag = adjustment
                select(rawMinutes: raw)
            }
    }

    private func relativePoint(_ point: CGPoint) -> CGPoint {
        let center = FocusDialArtwork.size / 2
        return CGPoint(x: point.x - center, y: point.y - center)
    }

    private var snapTargets: [FocusDial.SnapTarget] {
        FocusDial.snapTargets(start: inspection.start, busyEvents: busyEvents)
    }

    private func select(rawMinutes: Double) {
        let selection = FocusDial.selection(rawMinutes: rawMinutes, targets: snapTargets)
        setDuration(selection.minutes, snapped: selection.snappedToBoundary)
    }

    private func step(by delta: Int) {
        #if os(macOS)
        scrollMinutes = nil
        #endif
        let minutes = PomodoroEngine.clampedFocusDurationMinutes(engine.selectedDurationMinutes + delta)
        setDuration(minutes, snapped: snapTargets.contains { $0.minute == minutes })
    }

    private func setDuration(_ minutes: Int, snapped: Bool) {
        guard isReady, engine.phase == .ready, engine.selectedDurationMinutes != minutes else { return }
        engine.selectDuration(minutes: minutes)
        if snapped {
            #if os(iOS)
            snapFeedback += 1
            #elseif os(macOS)
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            #endif
        }
    }

    #if os(macOS)
    static func acceptsArrowModifiers(_ modifiers: EventModifiers) -> Bool {
        modifiers.isDisjoint(with: [.command, .control, .option, .shift])
    }

    private func scroll(_ delta: Double, reset: Bool) {
        if reset { scrollMinutes = nil }
        guard delta != 0 else { return }
        let selection = FocusDial.clamp((scrollMinutes ?? Double(engine.selectedDurationMinutes)) + delta)
        scrollMinutes = selection
        select(rawMinutes: selection)
    }
    #endif
}
