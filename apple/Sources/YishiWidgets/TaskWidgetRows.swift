import SwiftUI
import WidgetKit
import YishiCore
import YishiUI

enum TaskWidgetLink {
    static func tasks(_ id: UUID? = nil) -> URL? {
        URL(string: id.map { "yishi://tasks/\($0.uuidString)" } ?? "yishi://tasks")
    }
}

struct TaskWidgetEmptyState: View {
    var body: some View {
        Label {
            Text("All done", bundle: .module)
        } icon: {
            Image(systemName: "checkmark")
                .widgetAccentable()
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct TaskWidgetDueText: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    let task: TaskWidgetItem
    let date: Date

    var body: some View {
        if let deadline = task.displayDeadline(calendar: calendar) {
            let day = PlanningFormatting.taskDayLabel(deadline, relativeTo: date, calendar: calendar, locale: locale)
            let overdue = task.isDueAllDay
                ? calendar.startOfDay(for: deadline) < calendar.startOfDay(for: date)
                : deadline <= date
            if overdue {
                Text("Overdue", bundle: .module)
            } else if task.isDueAllDay {
                Text(verbatim: day)
            } else {
                let time = PlanningFormatting.taskTimeLabel(deadline, calendar: calendar, locale: locale)
                Text("\(day) \(time)", bundle: .module).monospacedDigit()
            }
        } else {
            Text("No deadline", bundle: .module)
        }
    }
}

struct TaskWidgetQuadrantDot: View {
    let quadrant: EisenhowerQuadrant
    let usesColor: Bool

    var body: some View {
        Circle()
            .fill(usesColor ? YishiPalette.quadrantDot(for: quadrant) : .primary)
            .frame(width: 6, height: 6)
            .widgetAccentable()
            .accessibilityHidden(true)
    }
}

struct TaskWidgetCompleteButton: View {
    let task: TaskWidgetItem
    let compact: Bool

    var body: some View {
        Button(intent: CompleteWidgetTaskIntent(taskID: task.id)) {
            Image(systemName: "circle")
                .font(.system(size: compact ? 13 : 20))
                .foregroundStyle(.secondary)
                .frame(width: compact ? 18 : 28, height: compact ? 18 : 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Complete \(task.title)", bundle: .module))
        .accessibilityIdentifier("widget-task-complete")
    }
}

struct TaskWidgetStartButton: View {
    let task: TaskWidgetItem
    let compact: Bool
    let usesColor: Bool

    var body: some View {
        Button(intent: StartWidgetTaskIntent(taskID: task.id)) {
            Image(systemName: compact ? "play.fill" : "play.circle.fill")
                .font(.system(size: compact ? 10 : 23, weight: .medium))
                .foregroundStyle(usesColor ? YishiPalette.focus : .primary)
                .frame(width: compact ? 18 : 28, height: compact ? 18 : 28)
                .contentShape(Rectangle())
                .widgetAccentable()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Start focus on \(task.title)", bundle: .module))
        .accessibilityIdentifier("widget-task-start")
    }
}

struct TaskWidgetRow: View {
    let task: TaskWidgetItem
    let destination: URL?
    let focused: Bool
    let isNext: Bool
    let allowStart: Bool
    let showsQuadrant: Bool
    let compact: Bool
    let usesColor: Bool

    var body: some View {
        HStack(spacing: 3) {
            TaskWidgetCompleteButton(task: task, compact: true)
            if let destination {
                Link(destination: destination) { title }
                    .buttonStyle(.plain)
            } else {
                title
            }
            if isNext && allowStart && !focused {
                TaskWidgetStartButton(task: task, compact: true, usesColor: usesColor)
            }
        }
    }

    private var title: some View {
        HStack(spacing: 4) {
            Text(verbatim: task.title)
                .font((compact ? Font.caption2 : .caption).weight(isNext ? .semibold : .regular))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .privacySensitive()
            if focused {
                Image(systemName: "scope")
                    .font(.caption2)
                    .foregroundStyle(usesColor ? YishiPalette.focus : .primary)
                    .widgetAccentable()
                    .accessibilityLabel(Text("Focusing", bundle: .module))
            }
            if showsQuadrant {
                TaskWidgetQuadrantDot(quadrant: task.quadrant, usesColor: usesColor)
            }
        }
        .contentShape(Rectangle())
    }
}

struct TaskWidgetEffort: View {
    let task: TaskWidgetItem
    let focusing: Bool
    let usesColor: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            pips(limit: 12)
            pips(limit: 6)
            pips(limit: 3)
        }
        .accessibilityLabel(Text("Pomodoros", bundle: .module))
        .accessibilityValue(Text("\(completed) of \(task.effort.count)", bundle: .module))
    }

    private var completed: Int {
        task.effort.count { $0 == .completed || ($0 == .active && !focusing) }
    }

    private func pips(limit: Int) -> some View {
        let displayed = Array(task.effort.prefix(limit))
        return HStack(spacing: 4) {
            ForEach(displayed.indices, id: \.self) { index in
                pip(displayed[index]).frame(width: 6, height: 6)
            }
            if task.effort.count > limit {
                Text("+\(task.effort.count - limit)", bundle: .module)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
    }

    @ViewBuilder
    private func pip(_ kind: EffortPip.Kind) -> some View {
        switch kind {
        case .completed:
            Circle().fill(.primary)
        case .active:
            Circle()
                .fill(focusing && usesColor ? YishiPalette.focus : .primary)
                .widgetAccentable(focusing)
        case .remaining:
            Circle().strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [1.5, 1]))
        }
    }
}
