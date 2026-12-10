import SwiftUI
import YishiCore

/// Pure Apple-native Braun circular Pomodoro dial with two-lap flow overrun,
/// outer next-60-minute meeting boundary arc, interactive `5m...60m` drag adjustment
/// with gentle pre-meeting magnetic snap, and native `.sensoryFeedback` haptics.
public struct AppleClockRingView: View {
    static let ringSize: CGFloat = 248
    static let lineWidth: CGFloat = 10
    static let outerArcSize: CGFloat = 272
    static let outerArcLineWidth: CGFloat = 4
    static let dialFrameSize: CGFloat = 276
    static let readyControlsBottomPadding: CGFloat = 54
    static let readyStatusMaxWidth: CGFloat = 152

    private let timeText: String
    private let progress: Double
    private let overrunProgress: Double
    private let phase: PomodoroPhase
    private let selectedPreset: FocusPreset
    private let selectedDurationMinutes: Int
    private let dialMeetingSnapshot: DialMeetingBoundarySnapshot?
    private let inspectionInfoLine: RibbonInspection.InfoLine
    private let onSelectPreset: (FocusPreset) -> Void
    private let onSelectDurationMinutes: (Int) -> Void

    @State private var previousDragMinutes: Double?
    @State private var wasSnappedToBoundary: Bool = false
    @State private var wasColliding: Bool = false
    @State private var snapFeedbackTrigger: Int = 0
    @State private var collisionFeedbackTrigger: Int = 0
    @State private var detentFeedbackTrigger: Int = 0

    public init(
        timeText: String,
        progress: Double,
        overrunProgress: Double,
        phase: PomodoroPhase,
        selectedPreset: FocusPreset,
        selectedDurationMinutes: Int? = nil,
        dialMeetingSnapshot: DialMeetingBoundarySnapshot? = nil,
        inspectionInfoLine: RibbonInspection.InfoLine = .hidden,
        onSelectPreset: @escaping (FocusPreset) -> Void,
        onSelectDurationMinutes: ((Int) -> Void)? = nil
    ) {
        self.timeText = timeText
        self.progress = progress
        self.overrunProgress = overrunProgress
        self.phase = phase
        self.selectedPreset = selectedPreset
        self.selectedDurationMinutes = selectedDurationMinutes ?? selectedPreset.minutes
        self.dialMeetingSnapshot = dialMeetingSnapshot
        self.inspectionInfoLine = inspectionInfoLine
        self.onSelectPreset = onSelectPreset
        self.onSelectDurationMinutes = onSelectDurationMinutes ?? { minutes in
            if let preset = FocusPreset(rawValue: minutes) {
                onSelectPreset(preset)
            }
        }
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

    private var readyDialFraction: Double {
        max(0, min(1, Double(selectedDurationMinutes) / DayTimelineEngine.dialHorizonMinutes))
    }

    private var numeralFontSize: CGFloat {
        timeText.count > 5 ? 44 : 56
    }

    private var showsOuterMeetingArcs: Bool {
        guard let snapshot = dialMeetingSnapshot, !snapshot.meetingArcs.isEmpty else {
            return false
        }
        return phase == .ready || phase == .focusing || phase == .paused
    }

    public var body: some View {
        ZStack {
            if showsOuterMeetingArcs, let snapshot = dialMeetingSnapshot {
                outerMeetingArcLayer(snapshot: snapshot)
            }

            ringLayers
                .frame(width: Self.ringSize, height: Self.ringSize)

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
                readyInteriorControls
                    .padding(.bottom, Self.readyControlsBottomPadding)
                    .transition(.opacity)
            }
        }
        .frame(width: Self.dialFrameSize, height: Self.dialFrameSize)
        .contentShape(Circle())
        .gesture(dialDragGesture)
        .animation(.easeInOut(duration: 0.25), value: phase == .ready)
        .sensoryFeedback(.alignment, trigger: snapFeedbackTrigger)
        .sensoryFeedback(.warning, trigger: collisionFeedbackTrigger)
        .sensoryFeedback(.selection, trigger: detentFeedbackTrigger)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(readyAccessibilityValue)
    }

    @ViewBuilder
    private var ringLayers: some View {
        if isOverrunStyle {
            Circle()
                .stroke(YishiPalette.focus, style: StrokeStyle(lineWidth: Self.lineWidth))

            if clampedOverrunProgress > 0 {
                Circle()
                    .trim(from: 0, to: clampedOverrunProgress)
                    .stroke(
                        YishiPalette.overrun,
                        style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.35), value: clampedOverrunProgress)
            }
        } else if phase == .ready {
            Circle()
                .stroke(YishiPalette.focusTrack, style: StrokeStyle(lineWidth: Self.lineWidth))

            Circle()
                .trim(from: 0, to: readyDialFraction)
                .stroke(
                    YishiPalette.focus,
                    style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            readyDialThumb
        } else {
            let trackColor: Color = phase == .breakTime ? Color.secondary.opacity(0.16) : YishiPalette.focusTrack
            let accentColor: Color = phase == .breakTime ? .secondary : YishiPalette.focus

            Circle()
                .stroke(trackColor, style: StrokeStyle(lineWidth: Self.lineWidth))

            Circle()
                .trim(from: 0, to: clampedProgress)
                .stroke(
                    accentColor,
                    style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.35), value: clampedProgress)
        }
    }

    private var readyDialThumb: some View {
        let angle = readyDialFraction * 2.0 * .pi - (.pi / 2.0)
        let radius = Self.ringSize / 2.0
        return Circle()
            .fill(YishiPalette.focus)
            .frame(width: 16, height: 16)
            .overlay(
                Circle()
                    .stroke(YishiPalette.canvasBackground, lineWidth: 2.5)
            )
            .offset(
                x: CGFloat(cos(angle)) * radius,
                y: CGFloat(sin(angle)) * radius
            )
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func outerMeetingArcLayer(snapshot: DialMeetingBoundarySnapshot) -> some View {
        ZStack {
            ForEach(snapshot.meetingArcs) { arc in
                let startFraction = max(0, min(1, arc.startMinute / snapshot.horizonMinutes))
                let endFraction = max(startFraction, min(1, arc.endMinute / snapshot.horizonMinutes))

                Circle()
                    .trim(from: startFraction, to: endFraction)
                    .stroke(
                        YishiPalette.calendarBusyStroke,
                        style: StrokeStyle(lineWidth: Self.outerArcLineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                if let overlapStart = arc.overlapStartMinute,
                   let overlapEnd = arc.overlapEndMinute,
                   overlapEnd > overlapStart {
                    let oStart = max(0, min(1, overlapStart / snapshot.horizonMinutes))
                    let oEnd = max(oStart, min(1, overlapEnd / snapshot.horizonMinutes))
                    Circle()
                        .trim(from: oStart, to: oEnd)
                        .stroke(
                            YishiPalette.focus,
                            style: StrokeStyle(lineWidth: Self.outerArcLineWidth + 0.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                }
            }

            if phase == .ready, let boundaryMinute = snapshot.nearestBoundaryMinute {
                let angle = (Double(boundaryMinute) / snapshot.horizonMinutes) * 2.0 * .pi - (.pi / 2.0)
                let radius = Self.outerArcSize / 2.0
                Circle()
                    .fill(snapshot.isColliding ? YishiPalette.focus : YishiPalette.calendarBusyInk)
                    .frame(width: 5, height: 5)
                    .offset(
                        x: CGFloat(cos(angle)) * radius,
                        y: CGFloat(sin(angle)) * radius
                    )
            }
        }
        .frame(width: Self.outerArcSize, height: Self.outerArcSize)
        .allowsHitTesting(false)
    }

    private var readyInteriorControls: some View {
        let text = inspectionInfoLine.text()
        return VStack(spacing: 5) {
            presetMenuPill

            Text(text.isEmpty ? " " : text)
                .font(.system(size: 10.5, weight: inspectionInfoLine.isConflict ? .medium : .regular))
                .monospacedDigit()
                .foregroundStyle(inspectionInfoLine.isConflict ? YishiPalette.focus : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: Self.readyStatusMaxWidth)
                .accessibilityHidden(true)
        }
    }

    private var readyAccessibilityValue: String {
        let info = inspectionInfoLine.text()
        return phase == .ready && !info.isEmpty ? "\(timeText), \(info)" : timeText
    }

    private var dialDragGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                guard phase == .ready else { return }
                let center = Self.dialFrameSize / 2.0
                let dx = value.location.x - center
                let dy = value.location.y - center
                let distance = hypot(dx, dy)
                guard distance >= 56 else { return }

                var angle = atan2(dx, -dy)
                if angle < 0 {
                    angle += 2.0 * .pi
                }
                var rawMinutes = (angle / (2.0 * .pi)) * DayTimelineEngine.dialHorizonMinutes
                if previousDragMinutes == nil {
                    wasColliding = dialMeetingSnapshot?.isColliding ?? false
                }
                if let prev = previousDragMinutes {
                    if prev > 45 && rawMinutes < 15 {
                        rawMinutes = DayTimelineEngine.dialHorizonMinutes
                    } else if prev < 15 && rawMinutes > 45 {
                        rawMinutes = Double(PomodoroEngine.minFocusDurationMinutes)
                    }
                }
                previousDragMinutes = rawMinutes

                let boundary = dialMeetingSnapshot?.nearestBoundaryMinute
                let snap = DayTimelineEngine.snappedDialMinutes(
                    rawMinutes: rawMinutes,
                    boundaryMinute: boundary
                )
                applyDraggedSelection(snap: snap)
            }
            .onEnded { _ in
                previousDragMinutes = nil
                wasSnappedToBoundary = false
            }
    }

    private func applyDraggedSelection(snap: DialSnapResult) {
        let crossingIntoCollision = dialMeetingSnapshot?.meetingArcs.contains { arc in
            Double(snap.minutes) > arc.startMinute && arc.endMinute > arc.startMinute
        } ?? false

        if snap.snappedToBoundary && !wasSnappedToBoundary {
            snapFeedbackTrigger += 1
        } else if crossingIntoCollision && !wasColliding {
            collisionFeedbackTrigger += 1
        } else if snap.minutes != selectedDurationMinutes && snap.minutes % 5 == 0 {
            detentFeedbackTrigger += 1
        }

        wasSnappedToBoundary = snap.snappedToBoundary
        wasColliding = crossingIntoCollision

        if snap.minutes != selectedDurationMinutes {
            onSelectDurationMinutes(snap.minutes)
        }
    }

    private var presetMenuPill: some View {
        Menu {
            ForEach(FocusPreset.allCases) { preset in
                Button {
                    detentFeedbackTrigger += 1
                    onSelectPreset(preset)
                } label: {
                    if preset.minutes == selectedDurationMinutes {
                        Label(preset.label, systemImage: "checkmark")
                    } else {
                        Text(preset.label)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text("\(selectedDurationMinutes)m")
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
        .accessibilityValue("\(selectedDurationMinutes)m")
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
