import SwiftUI
import YishiCore

/// Pure Apple-native 2D label-free quadrant slack radar with tap-to-inspect and vertical-only importance drag.
public struct PlanningRadarView: View {
    private static let dotHitDiameter: CGFloat = 34

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let evaluations: [PlannedTaskEvaluation]
    private let nextTaskID: UUID?
    private let selectedTaskID: UUID?
    private let now: Date
    private let isCompact: Bool
    private let onSelectTask: (UUID) -> Void
    private let onActivateCallout: (UUID) -> Void
    private let onClearSelection: () -> Void
    private let onCommitImportance: (UUID, Double) -> Void

    @State private var draggingTaskID: UUID?
    @State private var draggingImportance: Double?

    public init(
        evaluations: [PlannedTaskEvaluation],
        nextTaskID: UUID?,
        selectedTaskID: UUID?,
        now: Date,
        isCompact: Bool = true,
        onSelectTask: @escaping (UUID) -> Void,
        onActivateCallout: @escaping (UUID) -> Void,
        onClearSelection: @escaping () -> Void,
        onCommitImportance: @escaping (UUID, Double) -> Void
    ) {
        self.evaluations = evaluations
        self.nextTaskID = nextTaskID
        self.selectedTaskID = selectedTaskID
        self.now = now
        self.isCompact = isCompact
        self.onSelectTask = onSelectTask
        self.onActivateCallout = onActivateCallout
        self.onClearSelection = onClearSelection
        self.onCommitImportance = onCommitImportance
    }

    private var usesImportanceMenu: Bool {
        isCompact && dynamicTypeSize.isAccessibilitySize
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
            .frame(minHeight: isCompact ? 168 : 260, maxHeight: isCompact ? 176 : .infinity)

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
        let q1Count = evaluations.filter { $0.quadrant == .q1 }.count
        let q2Count = evaluations.filter { $0.quadrant == .q2 }.count
        let summaryText = q1Count > 0
            ? String(localized: "Q2 on track: \(q2Count) · At risk: \(q1Count)", bundle: .module)
            : String(localized: "On track in Q2: \(q2Count)", bundle: .module)

        let summary = Text(summaryText)
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        let axis = Text("Horizontal axis: time remaining", bundle: .module)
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
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    onClearSelection()
                }
                .accessibilityHidden(true)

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

            ForEach(evaluations) { evaluation in
                dotView(
                    evaluation: evaluation,
                    size: size,
                    padX: padX,
                    padY: padY
                )
            }

            if let calloutEval = activeCalloutEvaluation {
                calloutView(
                    evaluation: calloutEval,
                    size: size,
                    padX: padX,
                    padY: padY
                )
            }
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
        padX: CGFloat,
        padY: CGFloat
    ) -> some View {
        let isDraggingThis = draggingTaskID == evaluation.id
        let effectiveImportance = isDraggingThis
            ? (draggingImportance ?? evaluation.task.importanceScore)
            : evaluation.task.importanceScore
        let effectiveY = 1.0 - effectiveImportance

        let cx = PlanningEngine.projectedX(for: evaluation.radarX, width: size.width, paddingX: padX)
        let cy = PlanningEngine.projectedY(for: effectiveY, height: size.height, paddingY: padY)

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
        return interactiveDot(dot, evaluation: evaluation, size: size, padY: padY)
        .position(x: cx, y: cy)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Radar point: \(evaluation.task.title)", bundle: .module))
        .accessibilityValue(
            Text(
                "\(evaluation.quadrant.rawValue), \(PlanningFormatting.durationLabel(minutes: evaluation.estimate.activeEstimateMinutes))",
                bundle: .module
            )
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("radar-task-\(evaluation.id)")
        .accessibilityAction(.default) {
            onSelectTask(evaluation.id)
        }
    }

    private func dotDragGesture(
        for evaluation: PlannedTaskEvaluation,
        size: CGSize,
        padY: CGFloat
    ) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("yishiRadarPlot"))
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
                if draggingTaskID == evaluation.id, let updated = draggingImportance {
                    draggingTaskID = nil
                    draggingImportance = nil
                    onCommitImportance(evaluation.id, updated)
                } else {
                    draggingTaskID = nil
                    draggingImportance = nil
                    onSelectTask(evaluation.id)
                }
            }
    }
}

private extension PlanningRadarView {
    func calloutView(
        evaluation: PlannedTaskEvaluation,
        size: CGSize,
        padX: CGFloat,
        padY: CGFloat
    ) -> some View {
        let isDraggingThis = draggingTaskID == evaluation.id
        let effectiveImportance = isDraggingThis
            ? (draggingImportance ?? evaluation.task.importanceScore)
            : evaluation.task.importanceScore
        let effectiveY = 1.0 - effectiveImportance
        let previewQuadrant = quadrantFor(
            isImportant: effectiveImportance >= TaskItem.importanceThreshold,
            isUrgent: evaluation.isUrgent
        )

        let cx = PlanningEngine.projectedX(for: evaluation.radarX, width: size.width, paddingX: padX)
        let cy = PlanningEngine.projectedY(for: effectiveY, height: size.height, paddingY: padY)
        let placeBelow = cy < size.height / 2
        let calloutWidth = min(224, max(1, size.width - 4))
        let left = min(max(2, cx - calloutWidth / 2), max(2, size.width - calloutWidth - 2))
        let gap = Self.dotHitDiameter / 2 + 1
        let anchorY = placeBelow ? cy + gap : cy - gap - size.height

        let ddlText = PlanningFormatting.deadlineLabel(for: evaluation.task, relativeTo: now)
        let durText = PlanningFormatting.durationLabel(minutes: evaluation.estimate.activeEstimateMinutes)

        let label = VStack(alignment: .leading, spacing: 2) {
            Text(evaluation.task.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text("\(previewQuadrant.rawValue) · \(durText) · \(ddlText)", bundle: .module)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(YishiPalette.hairline, lineWidth: 1)
        )
        .shadow(color: Color.primary.opacity(0.08), radius: 8, y: 4)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

        return Group {
            if isDraggingThis {
                label.allowsHitTesting(false)
                    .accessibilityHidden(true)
            } else {
                Button { onActivateCallout(evaluation.id) } label: { label }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("radar-callout-\(evaluation.id)")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: calloutWidth, height: size.height, alignment: placeBelow ? .top : .bottom)
        .offset(x: left, y: anchorY)
        .transition(.opacity)
    }

    var radarFooter: some View {
        let leftCue = isCompact
            ? String(localized: "Q1 At Risk", bundle: .module)
            : String(localized: "At risk (Q1)", bundle: .module)
        let rightCue = isCompact
            ? String(localized: "Q2 On Track", bundle: .module)
            : String(localized: "On track (Q2)", bundle: .module)

        let left = Text(leftCue)
            .fontWeight(.semibold)
            .foregroundStyle(YishiPalette.quadrantQ1Accent)
        let right = Text(rightCue)
            .fontWeight(.semibold)
            .foregroundStyle(YishiPalette.quadrantQ2Accent)
        let hint = Text(footerCenterHint)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)

        return Group {
            if isCompact {
                HStack(spacing: 6) {
                    left
                    Spacer(minLength: 4)
                    hint.fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    right
                }
            } else {
                VStack(spacing: 5) {
                    HStack {
                        left
                        Spacer()
                        right
                    }
                    hint
                }
            }
        }
        .font(.caption2)
        .padding(.horizontal, 4)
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
        return String(localized: "Release to set \(tier) (\(targetQ.rawValue) · Horizontal axis fixed)", bundle: .module)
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
        padY: CGFloat
    ) -> some View {
        if usesImportanceMenu {
            Button { onSelectTask(evaluation.id) } label: { dot }
                .buttonStyle(.plain)
                .contextMenu {
                    importancePicker(for: evaluation)
                }
        } else {
            dot.gesture(dotDragGesture(for: evaluation, size: size, padY: padY))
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
            Text("Importance (vertical axis)", bundle: .module)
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
