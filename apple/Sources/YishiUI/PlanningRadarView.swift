import SwiftUI
import YishiCore

/// Pure Apple-native 2D label-free quadrant slack radar with tap-to-inspect and vertical-only importance drag.
public struct PlanningRadarView: View {
    private struct CalloutMeasurement {
        let taskID: UUID
        let size: CGSize
    }

    private static let dotHitDiameter: CGFloat = 34
    private static let plotInset: CGFloat = 2

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let evaluations: [PlannedTaskEvaluation]
    private let nextTaskID: UUID?
    private let selectedTaskID: UUID?
    private let now: Date
    private let isCompact: Bool
    private let onSelectTask: (UUID) -> Void
    private let onActivateCallout: (UUID) -> Void
    private let onDismissCallout: () -> Void
    private let onClearSelection: () -> Void
    private let onCommitImportance: (UUID, Double) -> Void
    private let onCollapse: (() -> Void)?

    @State private var draggingTaskID: UUID?
    @State private var draggingImportance: Double?
    @State private var calloutMeasurement: CalloutMeasurement?
    @State private var accessibleCalloutHeight: CGFloat = 0

    public init(
        evaluations: [PlannedTaskEvaluation],
        nextTaskID: UUID?,
        selectedTaskID: UUID?,
        now: Date,
        isCompact: Bool = true,
        onSelectTask: @escaping (UUID) -> Void,
        onActivateCallout: @escaping (UUID) -> Void,
        onDismissCallout: @escaping () -> Void,
        onClearSelection: @escaping () -> Void,
        onCommitImportance: @escaping (UUID, Double) -> Void,
        onCollapse: (() -> Void)? = nil
    ) {
        self.evaluations = evaluations
        self.nextTaskID = nextTaskID
        self.selectedTaskID = selectedTaskID
        self.now = now
        self.isCompact = isCompact
        self.onSelectTask = onSelectTask
        self.onActivateCallout = onActivateCallout
        self.onDismissCallout = onDismissCallout
        self.onClearSelection = onClearSelection
        self.onCommitImportance = onCommitImportance
        self.onCollapse = onCollapse
    }

    private var usesImportanceMenu: Bool {
        isCompact && dynamicTypeSize.isAccessibilitySize
    }

    private var minimumPlotHeight: CGFloat {
        let standardHeight = CGFloat(isCompact ? 168 : 260)
        guard dynamicTypeSize.isAccessibilitySize else { return standardHeight }
        // The active label can be taller than the probe when its text uses a different font.
        let clearPlotHeight = PlanningRadarCalloutPlacement.minimumPlotHeight(
            estimatedCalloutHeight: accessibleCalloutHeight,
            measuredCalloutHeight: calloutMeasurement?.size.height ?? 0,
            dotRadius: Self.dotHitDiameter / 2
        )
        return max(standardHeight, clearPlotHeight + 2 * Self.plotInset)
    }

    private var activeCalloutEvaluation: PlannedTaskEvaluation? {
        let targetID = draggingTaskID ?? selectedTaskID
        guard let targetID else { return nil }
        return evaluations.first(where: { $0.id == targetID })
    }

    public var body: some View {
        VStack(spacing: isCompact ? 6 : 8) {
            if !isCompact {
                desktopSummaryHeader
            }

            GeometryReader { proxy in
                radarPlot(in: proxy.size)
            }
            .frame(minHeight: minimumPlotHeight, maxHeight: isCompact ? minimumPlotHeight + 8 : .infinity)
            .background {
                if dynamicTypeSize.isAccessibilitySize {
                    PlanningRadarCallout.heightProbe
                        .onGeometryChange(
                            for: CGFloat.self, of: { $0.size.height }, action: { accessibleCalloutHeight = $0 }
                        )
                }
            }

            radarFooter
        }
        .padding(isCompact ? 11 : 16)
        .background(
            RoundedRectangle(cornerRadius: isCompact ? 22 : 18, style: .continuous)
                .fill(YishiPalette.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: isCompact ? 22 : 18, style: .continuous)
                .stroke(YishiPalette.hairline, lineWidth: 1)
        )
    }

    private var desktopSummaryHeader: some View {
        let summary = Text(PlanningFormatting.radarSummary(evaluations))
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        let axis = Text("Further right means more time to spare", bundle: .module)
            .font(.caption2)
            .foregroundStyle(.tertiary)

        return ViewThatFits(in: .horizontal) {
            HStack {
                summary.fixedSize()
                Spacer(minLength: 8)
                axis.fixedSize()
            }
            summary.lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func radarPlot(in size: CGSize) -> some View {
        let width = max(1, size.width)
        let height = max(1, size.height)
        let padX = width * PlanningEngine.radarHorizontalPaddingRatio
        let padY = height * PlanningEngine.radarVerticalPaddingRatio
        let guardX = PlanningEngine.projectedX(
            for: PlanningEngine.guardLineX,
            width: width,
            paddingX: padX
        )
        let midY = PlanningEngine.projectedY(
            for: PlanningEngine.importanceAxisY,
            height: height,
            paddingY: padY
        )

        return ZStack(alignment: .topLeading) {
            quadrantTintZones(width: width, height: height, guardX: guardX, midY: midY)

            Rectangle()
                .fill(YishiPalette.radarAxis)
                .frame(width: max(0, width - 4), height: 1)
                .offset(x: 2, y: midY)
                .allowsHitTesting(false)

            VerticalLineShape()
                .stroke(
                    YishiPalette.radarAxis,
                    style: StrokeStyle(lineWidth: 1, dash: [3.5, 3.5])
                )
                .frame(width: 1, height: max(0, height - 4))
                .offset(x: guardX, y: 2)
                .allowsHitTesting(false)

            if let draggingID = draggingTaskID,
               let dragged = evaluations.first(where: { $0.id == draggingID }) {
                let lockedX = PlanningEngine.projectedX(
                    for: dragged.radarX,
                    width: width,
                    paddingX: padX
                )
                VerticalLineShape()
                    .stroke(
                        YishiPalette.focus.opacity(0.6),
                        style: StrokeStyle(lineWidth: 1.3, dash: [3, 3])
                    )
                    .frame(width: 1.3, height: max(0, height - 12))
                    .offset(x: lockedX, y: 6)
                    .allowsHitTesting(false)
            }

            plotInteractions(in: size, padX: padX, padY: padY)
        }
        .coordinateSpace(name: "yishiRadarPlot")
    }

    @ViewBuilder
    private func quadrantTintZones(
        width: CGFloat,
        height: CGFloat,
        guardX: CGFloat,
        midY: CGFloat
    ) -> some View {
        let gap: CGFloat = 3
        let inset: CGFloat = 2
        let leftWidth = max(0, guardX - gap - inset)
        let rightX = guardX + gap
        let rightWidth = max(0, width - rightX - inset)
        let topHeight = max(0, midY - gap - inset)
        let bottomY = midY + gap
        let bottomHeight = max(0, height - bottomY - inset)

        quadrantTile(.q1, width: leftWidth, height: topHeight, corner: .topLeading)
            .offset(x: inset, y: inset)
        quadrantTile(.q2, width: rightWidth, height: topHeight, corner: .topTrailing)
            .offset(x: rightX, y: inset)
        quadrantTile(.q3, width: leftWidth, height: bottomHeight, corner: .bottomLeading)
            .offset(x: inset, y: bottomY)
        quadrantTile(.q4, width: rightWidth, height: bottomHeight, corner: .bottomTrailing)
            .offset(x: rightX, y: bottomY)
    }

    private func quadrantTile(
        _ quadrant: EisenhowerQuadrant,
        width: CGFloat,
        height: CGFloat,
        corner: Alignment
    ) -> some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(YishiPalette.quadrantFill(for: quadrant))
            .overlay(alignment: corner) {
                Text(quadrant.rawValue)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(YishiPalette.quadrantAccent(for: quadrant).opacity(0.68))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
            }
            .frame(width: width, height: height)
            .allowsHitTesting(false)
    }

    private func dotView(
        evaluation: PlannedTaskEvaluation,
        size: CGSize,
        position: CGPoint,
        padY: CGFloat,
        onTap: @escaping () -> Void
    ) -> some View {
        let isDraggingThis = draggingTaskID == evaluation.id
        let effectiveImportance = importance(for: evaluation)

        let isNext = evaluation.id == nextTaskID
        let isSelected = evaluation.id == selectedTaskID || isDraggingThis
        let isHighEffort = evaluation.estimate.activeEstimateMinutes >= 100
        let baseRadius: CGFloat = isCompact
            ? (isHighEffort ? 5.8 : 4.7)
            : (isHighEffort ? 7.4 : 5.8)
        let displayRadius = (isNext || isSelected) ? baseRadius + 1.1 : baseRadius

        let effectiveQuadrant = quadrantFor(
            isImportant: effectiveImportance >= TaskItem.importanceThreshold,
            isUrgent: evaluation.isUrgent
        )
        let dotFill: Color = isNext
            ? YishiPalette.quadrantQ1Accent
            : YishiPalette.quadrantDot(for: effectiveQuadrant)
        let ringColor: Color = isNext
            ? YishiPalette.quadrantQ1Accent
            : YishiPalette.quadrantAccent(for: effectiveQuadrant)

        let dot = ZStack {
            if isNext {
                Circle()
                    .fill(YishiPalette.quadrantQ1Accent.opacity(0.22))
                    .frame(width: (baseRadius + 6) * 2, height: (baseRadius + 6) * 2)
            }

            if isSelected {
                Circle()
                    .stroke(ringColor, lineWidth: 1.8)
                    .frame(width: (baseRadius + 5.5) * 2, height: (baseRadius + 5.5) * 2)
            }

            Circle()
                .fill(dotFill)
                .frame(width: displayRadius * 2, height: displayRadius * 2)
        }
        .frame(width: Self.dotHitDiameter, height: Self.dotHitDiameter)
        .contentShape(Circle())
        return interactiveDot(dot, evaluation: evaluation, size: size, padY: padY, onTap: onTap)
        .position(position)
        .accessibilityElement(children: .ignore)
        // Without this, the menu version reports an infinite activation point to VoiceOver.
        .accessibilityActivationPoint(.center)
        .accessibilityLabel(String(localized: "Radar point: \(evaluation.task.title)", bundle: .module))
        .accessibilityValue(
            Text(
                "\(PlanningFormatting.quadrantPreviewLabel(for: evaluation.quadrant)), \(PlanningFormatting.durationLabel(minutes: evaluation.estimate.activeEstimateMinutes))",
                bundle: .module
            )
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("radar-task-\(evaluation.id)")
        .accessibilityAction(.default, onTap)
    }

    private func dotDragGesture(
        for evaluation: PlannedTaskEvaluation,
        size: CGSize,
        padY: CGFloat
    ) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("yishiRadarPlot"))
            .onChanged { value in
                let dx = abs(value.translation.width)
                let dy = abs(value.translation.height)
                if draggingTaskID == nil && dy > 6 && dy >= dx * 0.7 {
                    draggingTaskID = evaluation.id
                }
                guard draggingTaskID == evaluation.id else { return }
                let usableHeight = max(1, size.height - padY * 2)
                let normalizedY = min(0.93, max(0.07, (value.location.y - padY) / usableHeight))
                draggingImportance = TaskItem.clampedImportance(1.0 - normalizedY)
            }
            .onEnded { _ in
                guard draggingTaskID == evaluation.id, let updated = draggingImportance else { return }
                draggingTaskID = nil
                draggingImportance = nil
                onCommitImportance(evaluation.id, updated)
            }
    }
}

private extension PlanningRadarView {
    @ViewBuilder
    func plotInteractions(in size: CGSize, padX: CGFloat, padY: CGFloat) -> some View {
        let radius = Self.dotHitDiameter / 2
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: Self.plotInset, dy: Self.plotInset)
        let width = min(224, max(1, bounds.width))
        let selected = activeCalloutEvaluation
        let positions = Dictionary(uniqueKeysWithValues: evaluations.map { evaluation in
            let x = PlanningEngine.projectedX(for: evaluation.radarX, width: size.width, paddingX: padX)
            let y = PlanningEngine.projectedY(for: 1 - importance(for: evaluation), height: size.height, paddingY: padY)
            return (evaluation.id, CGPoint(x: x, y: y))
        })
        let placement = calloutPlacement(selected, positions: positions, bounds: bounds, width: width)
        let isFallback = placement?.isFallback == true && draggingTaskID == nil

        Color.clear
            .contentShape(Rectangle())
            .onTapGesture {
                if isFallback { onDismissCallout() } else { onClearSelection() }
            }
            .accessibilityHidden(true)

        ForEach(evaluations) { evaluation in
            if let position = positions[evaluation.id],
               !isCovered(position, by: isFallback ? placement?.frame : nil, radius: radius) {
                dotView(evaluation: evaluation, size: size, position: position, padY: padY) {
                    if isFallback { onDismissCallout() } else { onSelectTask(evaluation.id) }
                }
            }
        }

        if let selected {
            PlanningRadarCallout(
                evaluation: selected,
                quadrant: quadrantFor(
                    isImportant: importance(for: selected) >= TaskItem.importanceThreshold,
                    isUrgent: selected.isUrgent
                ),
                now: now, width: width, placement: placement, isPreview: draggingTaskID != nil,
                onActivate: { if isFallback { onDismissCallout() } else { onActivateCallout(selected.id) } },
                onMeasure: { calloutMeasurement = CalloutMeasurement(taskID: selected.id, size: $0) }
            )
            .id(selected.id)
        }
    }

    func calloutPlacement(
        _ selected: PlannedTaskEvaluation?, positions: [UUID: CGPoint], bounds: CGRect, width: CGFloat
    ) -> PlanningRadarCalloutPlacement? {
        guard let selected, let center = positions[selected.id], let calloutMeasurement,
              calloutMeasurement.taskID == selected.id, abs(calloutMeasurement.size.width - width) < 1 else { return nil }
        if dynamicTypeSize.isAccessibilitySize, bounds.height + 2 * Self.plotInset + 0.5 < minimumPlotHeight {
            return nil
        }
        let otherDots = positions.compactMap { $0.key == selected.id ? nil : $0.value }
        return PlanningRadarCalloutPlacement.resolve(
            calloutSize: calloutMeasurement.size, in: bounds, selected: center,
            otherDots: otherDots, dotRadius: Self.dotHitDiameter / 2
        )
    }

    func isCovered(_ position: CGPoint, by frame: CGRect?, radius: CGFloat) -> Bool {
        guard let frame else { return false }
        return PlanningRadarCalloutPlacement.intersects(frame, dotAt: position, radius: radius)
    }

    func importance(for evaluation: PlannedTaskEvaluation) -> Double {
        if draggingTaskID == evaluation.id, let draggingImportance { return draggingImportance }
        return evaluation.task.importanceScore
    }

    var radarFooter: some View {
        let left = Text(PlanningFormatting.urgencyLabel(isUrgent: true))
            .fontWeight(.semibold)
            .foregroundStyle(YishiPalette.quadrantQ1Accent)
        let right = Text(PlanningFormatting.urgencyLabel(isUrgent: false))
            .fontWeight(.semibold)
            .foregroundStyle(YishiPalette.quadrantQ2Accent)
        let hint = Text(footerCenterHint)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)

        let fitsOneRow = isCompact && !dynamicTypeSize.isAccessibilitySize
        return Group {
            if fitsOneRow && onCollapse == nil {
                HStack(spacing: 6) {
                    left
                    Spacer(minLength: 4)
                    hint.fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    right
                }
            } else {
                // On iPhone the two rows are no taller than a hint of two lines, so a short list needs no scrolling.
                VStack(spacing: fitsOneRow ? 0 : 5) {
                    HStack {
                        left
                        Spacer()
                        right
                    }
                    .overlay { collapseButton }
                    hint
                }
            }
        }
        .font(.caption2)
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    var collapseButton: some View {
        if let onCollapse {
            Button(action: onCollapse) {
                Image(systemName: "chevron.up")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 60, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Collapse Radar", bundle: .module))
            .accessibilityIdentifier("planning-radar-collapse")
        }
    }

    var footerCenterHint: String {
        guard let draggingID = draggingTaskID,
              let score = draggingImportance,
              let eval = evaluations.first(where: { $0.id == draggingID }) else {
            if usesImportanceMenu {
                return String(localized: "Tap to show in list · Touch and hold for importance", bundle: .module)
            }
            return String(localized: "Tap to show in list · Drag vertically to set importance", bundle: .module)
        }
        let tier = PlanningFormatting.importanceTierLabel(for: score)
        let targetQ = quadrantFor(
            isImportant: score >= TaskItem.importanceThreshold,
            isUrgent: eval.isUrgent
        )
        return String(localized: "Release to set \(tier) (\(targetQ.rawValue))", bundle: .module)
    }

    func quadrantFor(isImportant: Bool, isUrgent: Bool) -> EisenhowerQuadrant {
        switch (isImportant, isUrgent) {
        case (true, true): .q1
        case (true, false): .q2
        case (false, true): .q3
        case (false, false): .q4
        }
    }

    @ViewBuilder
    func interactiveDot(
        _ dot: some View,
        evaluation: PlannedTaskEvaluation,
        size: CGSize,
        padY: CGFloat,
        onTap: @escaping () -> Void
    ) -> some View {
        if usesImportanceMenu {
            // The dots share one list row at these text sizes, and a list row shows only one context menu.
            Menu { importancePicker(for: evaluation) } label: { dot } primaryAction: { onTap() }
                .buttonStyle(.plain)
        } else {
            dot.gesture(
                dotDragGesture(for: evaluation, size: size, padY: padY)
                    .exclusively(before: TapGesture().onEnded { onTap() })
            )
        }
    }

    func importancePicker(for evaluation: PlannedTaskEvaluation) -> some View {
        let current = PlanningFormatting.importanceTier(for: evaluation.task.importanceScore)
        let selection = Binding(
            get: { current },
            set: { tier in
                guard tier != current else { return }
                onCommitImportance(evaluation.id, tier.score)
            }
        )
        return Picker(selection: selection) {
            ForEach(TaskImportancePreset.allCases, id: \.self) { tier in
                Text(PlanningFormatting.importanceTierLabel(for: tier.score)).tag(tier)
            }
        } label: {
            Text("Importance", bundle: .module)
        }
        .pickerStyle(.inline)
    }
}

#if os(macOS)
struct PlanningRadarDismissShortcut: View {
    let enabled: Bool
    let dismiss: () -> Void

    var body: some View {
        if enabled {
            Button(action: dismiss) { EmptyView() }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityHidden(true)
        }
    }
}
#endif

private struct VerticalLineShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}
