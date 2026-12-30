import SwiftUI
import YishiCore

/// What a tap or a drag on the radar does.
struct PlanningRadarActions {
    let onSelectTask: (UUID) -> Void
    let onActivateCallout: (UUID) -> Void
    let onDismissCallout: () -> Void
    let onClearSelection: () -> Void
    let onCommitImportance: (UUID, Double) -> Void
}

/// The tiles and dots of the radar, with tap-to-inspect and vertical-only importance drag.
struct PlanningRadarPlot: View {
    /// The closed end of the iPhone radar: the groups of its dots and its text scale.
    struct Line {
        let groups: [PlanningRadarLineGroup]
        let scale: CGFloat
    }

    private struct CalloutMeasurement {
        let taskID: UUID
        let size: CGSize
    }

    private static let dotHitDiameter: CGFloat = 34
    private static let plotInset: CGFloat = PlanningRadarOpening.Tiles.open.inset

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let evaluations: [PlannedTaskEvaluation]
    let nextTaskID: UUID?
    let selectedTaskID: UUID?
    let now: Date
    let isCompact: Bool
    let actions: PlanningRadarActions
    var opening = PlanningRadarOpening(progress: 1)
    /// Without a line the plot is always open and picks its own height.
    var line: Line?
    var takesInput = true

    @State private var draggingTaskID: UUID?
    @State private var draggingImportance: Double?
    @State private var calloutMeasurement: CalloutMeasurement?
    @State private var accessibleCalloutHeight: CGFloat = 0

    private var usesImportanceMenu: Bool {
        takesInput && isCompact && dynamicTypeSize.isAccessibilitySize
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
        guard opening.calloutOpacity > 0, let targetID = draggingTaskID ?? selectedTaskID else { return nil }
        return evaluations.first(where: { $0.id == targetID })
    }

    var body: some View {
        GeometryReader { proxy in
            radarPlot(in: proxy.size)
        }
        .frame(
            minHeight: line == nil ? minimumPlotHeight : nil,
            maxHeight: line == nil && isCompact ? minimumPlotHeight + 8 : .infinity
        )
        .background {
            if line == nil, dynamicTypeSize.isAccessibilitySize {
                PlanningRadarCallout.heightProbe
                    .onGeometryChange(
                        for: CGFloat.self, of: { $0.size.height }, action: { accessibleCalloutHeight = $0 }
                    )
            }
        }
        .allowsHitTesting(takesInput)
        .accessibilityHidden(!takesInput)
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
                .opacity(opening.labelOpacity)
                .allowsHitTesting(false)

            VerticalLineShape()
                .stroke(
                    YishiPalette.radarAxis,
                    style: StrokeStyle(lineWidth: 1, dash: [3.5, 3.5])
                )
                .frame(width: 1, height: max(0, height - 4))
                .offset(x: guardX, y: 2)
                .opacity(opening.labelOpacity)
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

            plotInteractions(in: size, padY: padY)
        }
        .coordinateSpace(name: PlanningRadarDotGesture.space)
    }

    @ViewBuilder
    private func quadrantTintZones(
        width: CGFloat,
        height: CGFloat,
        guardX: CGFloat,
        midY: CGFloat
    ) -> some View {
        let tiles = opening.tiles(lineHeight: PlanningRadarOpening.lineHeight(scale: line?.scale ?? 1))
        let leftWidth = max(0, guardX - tiles.sideGap - tiles.inset)
        let rightX = guardX + tiles.sideGap
        let rightWidth = max(0, width - rightX - tiles.inset)
        let topHeight = max(0, midY - tiles.rowGap - tiles.inset)
        let bottomY = midY + tiles.rowGap
        let bottomHeight = max(0, height - bottomY - tiles.inset)
        let (outer, inner) = (tiles.outerRadius, tiles.innerRadius)

        quadrantTile(.q1, width: leftWidth, height: topHeight, radii: .init(
            topLeading: outer, bottomLeading: inner, bottomTrailing: inner, topTrailing: inner
        ))
        .offset(x: tiles.inset, y: tiles.inset)
        quadrantTile(.q2, width: rightWidth, height: topHeight, radii: .init(
            topLeading: inner, bottomLeading: inner, bottomTrailing: inner, topTrailing: outer
        ))
        .offset(x: rightX, y: tiles.inset)
        quadrantTile(.q3, width: leftWidth, height: bottomHeight, radii: .init(
            topLeading: inner, bottomLeading: outer, bottomTrailing: inner, topTrailing: inner
        ))
        .offset(x: tiles.inset, y: bottomY)
        quadrantTile(.q4, width: rightWidth, height: bottomHeight, radii: .init(
            topLeading: inner, bottomLeading: inner, bottomTrailing: outer, topTrailing: inner
        ))
        .offset(x: rightX, y: bottomY)
    }

    /// The two tiles at the left edge name the importance axis. The line has no importance, so both rows start in the
    /// colors of the upper one.
    private func quadrantTile(
        _ quadrant: EisenhowerQuadrant, width: CGFloat, height: CGFloat, radii: RectangleCornerRadii
    ) -> some View {
        let lineFill = YishiPalette.quadrantFill(for: quadrant.isUrgent ? .q1 : .q2)
        let fill = YishiPalette.quadrantFill(for: quadrant)
        let isMixed = !quadrant.isImportant && opening.fraction < 1
        return UnevenRoundedRectangle(cornerRadii: radii, style: .continuous)
            .fill(isMixed ? lineFill.mix(with: fill, by: opening.fraction, in: .device) : fill)
            .overlay(alignment: quadrant.isImportant ? .topLeading : .bottomLeading) {
                if quadrant.isUrgent, opening.labelOpacity > 0 {
                    Text(quadrant.isImportant ? "Important" : "Normal", bundle: .module)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .opacity(opening.labelOpacity)
                }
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
        let lineDiameter = PlanningRadarLineDot.diameter(count: 1, isNext: isNext) * (line?.scale ?? 1)
        let diameter = opening.between(lineDiameter, displayRadius * 2)
        let lineHalo = lineDiameter + PlanningRadarLineDot.halo * (line?.scale ?? 1)
        let halo = opening.between(lineHalo, (baseRadius + 6) * 2)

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
                    .frame(width: halo, height: halo)
            }

            if isSelected {
                Circle()
                    .stroke(ringColor, lineWidth: 1.8)
                    .frame(width: (baseRadius + 5.5) * 2, height: (baseRadius + 5.5) * 2)
                    .opacity(opening.labelOpacity)
            }

            Circle()
                .fill(dotFill)
                .frame(width: diameter, height: diameter)
        }
        .frame(width: Self.dotHitDiameter, height: Self.dotHitDiameter)
        .contentShape(Circle())
        return interactiveDot(dot, evaluation: evaluation, size: size, padY: padY, onTap: onTap)
        .position(position)
        .accessibilityElement(children: .ignore)
        // Without this, the menu version reports an infinite activation point to VoiceOver.
        .accessibilityActivationPoint(.center)
        .modifier(PlanningRadarDotDescription(
            title: evaluation.task.title, quadrant: evaluation.quadrant,
            minutes: evaluation.estimate.activeEstimateMinutes, usesImportanceMenu: usesImportanceMenu
        ))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("radar-task-\(evaluation.id)")
        .accessibilityAction(.default, onTap)
    }

    private func move(_ evaluation: PlannedTaskEvaluation, by value: DragGesture.Value, size: CGSize, padY: CGFloat) {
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

    private func release(_ evaluation: PlannedTaskEvaluation) {
        guard let updated = draggingImportance, draggingTaskID == evaluation.id else { return }
        putBack(evaluation)
        actions.onCommitImportance(evaluation.id, updated)
    }

    private func putBack(_ evaluation: PlannedTaskEvaluation) {
        guard draggingTaskID == evaluation.id else { return }
        draggingTaskID = nil
        draggingImportance = nil
    }
}

private extension PlanningRadarPlot {
    @ViewBuilder
    func plotInteractions(in size: CGSize, padY: CGFloat) -> some View {
        let radius = Self.dotHitDiameter / 2
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: Self.plotInset, dy: Self.plotInset)
        let width = min(224, max(1, bounds.width))
        let selected = activeCalloutEvaluation
        let positions = dotPositions(in: size)
        let places = linePlaces
        let placement = calloutPlacement(selected, positions: positions, bounds: bounds, width: width)
        let isFallback = placement?.isFallback == true && draggingTaskID == nil

        Color.clear
            .contentShape(Rectangle())
            .onTapGesture {
                if isFallback { actions.onDismissCallout() } else { actions.onClearSelection() }
            }
            .accessibilityHidden(true)

        ForEach(evaluations) { evaluation in
            if let position = positions[evaluation.id],
               !isCovered(position, by: isFallback ? placement?.frame : nil, radius: radius) {
                dotView(evaluation: evaluation, size: size, position: position, padY: padY) {
                    if isFallback { actions.onDismissCallout() } else { actions.onSelectTask(evaluation.id) }
                }
                .opacity(places[evaluation.id]?.isInNumber == true ? 1 - opening.ringOpacity : 1)
                .zIndex(places[evaluation.id]?.order ?? 0)
            }
        }

        if let line, opening.ringOpacity > 0 {
            ForEach(line.groups.filter { $0.evaluations.count > 1 }) { group in
                PlanningRadarLineDot(group: group, nextTaskID: nextTaskID, scale: line.scale)
                    .position(opening.number(group, size: size))
                    .opacity(opening.ringOpacity)
                    .zIndex(group.id.flatMap { places[$0]?.order } ?? 0)
                    .allowsHitTesting(false)
            }
        }

        if let selected {
            PlanningRadarCallout(
                evaluation: selected,
                importance: importance(for: selected),
                now: now, width: width, placement: placement, isPreview: draggingTaskID != nil,
                onActivate: { if isFallback { actions.onDismissCallout() } else { actions.onActivateCallout(selected.id) } },
                onMeasure: { calloutMeasurement = CalloutMeasurement(taskID: selected.id, size: $0) }
            )
            .id(selected.id)
            .opacity(opening.calloutOpacity)
            .zIndex(Double(evaluations.count))
        }
    }

    func dotPositions(in size: CGSize) -> [UUID: CGPoint] {
        guard let line else {
            return Dictionary(uniqueKeysWithValues: evaluations.map {
                ($0.id, PlanningRadarOpening.openDot($0, importance: importance(for: $0), size: size))
            })
        }
        return Dictionary(uniqueKeysWithValues: line.groups.flatMap { group in
            group.evaluations.map {
                ($0.id, opening.dot($0, importance: importance(for: $0), in: group, size: size))
            }
        })
    }

    /// The line draws its dots from left to right, and some of them in a number. The open radar draws them all in the
    /// order of the list.
    var linePlaces: [UUID: (order: Double, isInNumber: Bool)] {
        guard let line, opening.ringOpacity > 0 else { return [:] }
        return Dictionary(uniqueKeysWithValues: line.groups.enumerated().flatMap { index, group in
            group.evaluations.map { ($0.id, (Double(index), group.evaluations.count > 1)) }
        })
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
            dot.modifier(PlanningRadarDotGesture(
                onMove: { move(evaluation, by: $0, size: size, padY: padY) },
                onRelease: { release(evaluation) },
                onCancel: { putBack(evaluation) },
                onTap: onTap
            ))
        }
    }

    func importancePicker(for evaluation: PlannedTaskEvaluation) -> some View {
        let current = PlanningFormatting.importanceTier(for: evaluation.task.importanceScore)
        let selection = Binding(
            get: { current },
            set: { tier in
                guard tier != current else { return }
                actions.onCommitImportance(evaluation.id, tier.score)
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

private struct VerticalLineShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}
