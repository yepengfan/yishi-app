import SwiftUI
import WidgetKit
import YishiCore
import YishiUI

struct TaskWidgetQuadrants: View {
    @Environment(\.locale) private var locale
    let buckets: [EisenhowerQuadrant: TaskWidgetSnapshot.QuadrantBucket]
    let urgentCount: Int
    let onTrackCount: Int
    let nextID: UUID?
    let focusID: UUID?
    let canStart: Bool
    let isCompact: Bool
    let usesColor: Bool

    var body: some View {
        VStack(spacing: isCompact ? 3 : 5) {
            Grid(horizontalSpacing: 5, verticalSpacing: 5) {
                GridRow {
                    cell(.q1)
                    cell(.q2)
                }
                GridRow {
                    cell(.q3)
                    cell(.q4)
                }
            }
            HStack(spacing: 8) {
                sideCount(urgentCount, isUrgent: true)
                Spacer(minLength: 0)
                sideCount(onTrackCount, isUrgent: false)
            }
            .padding(.horizontal, 4)
        }
    }

    private func sideCount(_ count: Int, isUrgent: Bool) -> some View {
        Text(verbatim: PlanningFormatting.urgencyCount(count, isUrgent: isUrgent, locale: locale))
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(usesColor ? YishiPalette.quadrantAccent(for: isUrgent ? .q1 : .q2) : .secondary)
            .lineLimit(1)
    }

    private func cell(_ quadrant: EisenhowerQuadrant) -> some View {
        let bucket = buckets[quadrant]
        let tasks = bucket?.visible ?? []
        return VStack(alignment: .leading, spacing: 1) {
            if !isCompact {
                // The right cells keep the empty line, so the rows of both sides stay level.
                Text(verbatim: PlanningFormatting.importanceLabel(isImportant: quadrant.isImportant, locale: locale))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .opacity(quadrant.isUrgent ? 1 : 0)
                    .accessibilityHidden(true)
            }
            if tasks.isEmpty {
                Text(verbatim: "-")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
                    .accessibilityHidden(true)
            }
            ForEach(tasks) { task in
                TaskWidgetRow(
                    task: task, destination: TaskWidgetLink.tasks(), focused: focusID == task.id, isNext: nextID == task.id,
                    allowStart: canStart, showsQuadrant: false, compact: true, usesColor: usesColor
                )
            }
            let overflow = bucket?.overflow ?? 0
            if overflow > 0 {
                Text("\(overflow) more", bundle: .module)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
                    .lineLimit(1)
            }
        }
        .padding(isCompact ? 5 : 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isCompact ? .leading : .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 10)
                .fill(tileFill(quadrant, usesColor: usesColor))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: PlanningFormatting.priorityLabel(for: quadrant, locale: locale)))
    }
}

struct TaskWidgetRadar: View {
    let tasks: [TaskWidgetItem]
    let nextID: UUID
    let usesColor: Bool

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let padX = width * PlanningEngine.radarHorizontalPaddingRatio
            let padY = height * PlanningEngine.radarVerticalPaddingRatio
            let split = PlanningEngine.projectedX(for: PlanningEngine.guardLineX, width: width, paddingX: padX)
            ZStack(alignment: .topLeading) {
                VStack(spacing: 2) {
                    zoneRow(.q1, .q2, split: split)
                    zoneRow(.q3, .q4, split: split)
                }
                ForEach(tasks) { task in
                    dot(task)
                        .position(
                            x: PlanningEngine.projectedX(for: task.radarX, width: width, paddingX: padX),
                            y: PlanningEngine.projectedY(for: task.radarY, height: height, paddingY: padY)
                        )
                        .zIndex(task.id == nextID ? 1 : 0)
                }
            }
            .clipShape(.rect(cornerRadius: 8))
        }
        .accessibilityHidden(true)
    }

    private func zoneRow(
        _ left: EisenhowerQuadrant, _ right: EisenhowerQuadrant, split: CGFloat
    ) -> some View {
        HStack(spacing: 2) {
            Rectangle().fill(tileFill(left, usesColor: usesColor)).frame(width: max(0, split - 1))
            Rectangle().fill(tileFill(right, usesColor: usesColor))
        }
    }

    private func dot(_ task: TaskWidgetItem) -> some View {
        let isNext = task.id == nextID
        let color = usesColor ? (isNext ? YishiPalette.focus : YishiPalette.quadrantDot(for: task.quadrant)) : .primary
        return ZStack {
            if isNext {
                Circle().strokeBorder(color, lineWidth: 1).frame(width: 13, height: 13)
            }
            Circle().fill(color).frame(width: isNext ? 7 : 5, height: isNext ? 7 : 5)
        }
        .widgetAccentable(isNext)
    }
}

private func tileFill(_ quadrant: EisenhowerQuadrant, usesColor: Bool) -> Color {
    usesColor ? YishiPalette.quadrantFill(for: quadrant) : .primary.opacity(0.07)
}
