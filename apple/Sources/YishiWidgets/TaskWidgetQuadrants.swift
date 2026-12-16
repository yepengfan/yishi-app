import SwiftUI
import WidgetKit
import YishiCore
import YishiUI

struct TaskWidgetQuadrants: View {
    let buckets: [EisenhowerQuadrant: TaskWidgetSnapshot.QuadrantBucket]
    let nextID: UUID?
    let focusID: UUID?
    let canStart: Bool
    let isCompact: Bool
    let usesColor: Bool

    var body: some View {
        GeometryReader { geometry in
            let spacing: CGFloat = 5
            let width = max(0, (geometry.size.width - spacing) / 2)
            let height = max(0, (geometry.size.height - spacing) / 2)
            VStack(spacing: spacing) {
                ForEach([EisenhowerQuadrant.q1, .q3], id: \.self) { quadrant in
                    HStack(spacing: spacing) {
                        cell(quadrant).frame(width: width, height: height)
                        cell(quadrant == .q1 ? .q2 : .q4).frame(width: width, height: height)
                    }
                }
            }
        }
    }

    private func cell(_ quadrant: EisenhowerQuadrant) -> some View {
        let bucket = buckets[quadrant]
        let tasks = bucket?.visible ?? []
        let destination = TaskWidgetLink.tasks()
        return VStack(alignment: .leading, spacing: 1) {
            if let destination {
                Link(destination: destination) { header(quadrant, count: bucket?.total ?? 0) }
                    .buttonStyle(.plain)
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
                    task: task, destination: destination, focused: focusID == task.id, isNext: nextID == task.id,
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
            Spacer(minLength: 0)
        }
        .padding(isCompact ? 5 : 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 10)
                .fill(tileFill(quadrant, usesColor: usesColor))
        }
    }

    private func header(_ quadrant: EisenhowerQuadrant, count: Int) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: quadrant.rawValue)
            Spacer(minLength: 0)
            Text(count, format: .number).monospacedDigit()
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(usesColor ? YishiPalette.quadrantAccent(for: quadrant) : .secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(quadrant.rawValue), \(count) tasks", bundle: .module))
        .contentShape(Rectangle())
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
