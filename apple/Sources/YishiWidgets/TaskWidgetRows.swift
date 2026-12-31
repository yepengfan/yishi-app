import SwiftUI
import WidgetKit
import YishiCore
import YishiUI

enum TaskWidgetLink {
    static let schedule = URL(string: "yishi://schedule")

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
            if task.isOverdue(at: date, calendar: calendar) {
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

extension EnvironmentValues {
    /// When a row came to its place, for the rows that moved up a moment ago.
    @Entry var widgetRowMoves: [UUID: Date] = [:]
}

extension View {
    /// A completed task stays for a few seconds, quieter than the open ones around it. The title and its line fade as
    /// one, because `.secondary` is translucent and the line would show darker on top of the letters.
    @ViewBuilder
    func widgetTaskTitle(isDone: Bool) -> some View {
        if isDone { strikethrough().compositingGroup().opacity(0.55) } else { self }
    }

    /// Gone, but the row keeps its layout.
    @ViewBuilder
    func hiddenInPlace(_ isHidden: Bool) -> some View {
        if isHidden { hidden() } else { self }
    }
}

struct TaskWidgetCompleteButton: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.widgetRowMoves) private var moves
    let task: TaskWidgetItem
    let compact: Bool

    var body: some View {
        Button(intent: CompleteWidgetTaskIntent(task: task, movedAt: moves[task.id])) {
            Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                .font(.system(size: compact ? 13 : 20))
                .foregroundStyle(tint)
                .widgetAccentable(task.isDone)
                .frame(width: compact ? 18 : 28, height: compact ? 18 : 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("widget-task-complete")
    }

    private var tint: Color {
        guard task.isDone else { return .secondary }
        return renderingMode == .fullColor ? YishiPalette.quadrantQ2Accent : .primary
    }

    private var label: Text {
        if task.isDone {
            return Text("Undo completion of \(task.title)", bundle: .module)
        }
        if let step = task.checklist?.next {
            return Text("Check \(step.title)", bundle: .module)
        }
        return Text("Complete \(task.title)", bundle: .module)
    }
}

struct TaskWidgetStepLine: View {
    let checklist: TaskWidgetItem.Checklist
    let usesColor: Bool
    var isDone = false

    var body: some View {
        Group {
            if let step = checklist.next {
                HStack(spacing: 4) {
                    Gauge(value: Double(checklist.done), in: 0...Double(checklist.total)) {
                        EmptyView()
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .tint(usesColor ? YishiPalette.focus : .primary)
                    .frame(width: 56, height: 56)
                    .scaleEffect(12.0 / 56)
                    .frame(width: 12, height: 12)
                    .widgetAccentable()
                    .accessibilityHidden(true)
                    Text("Next: \(step.title)", bundle: .module)
                        .lineLimit(1)
                        .privacySensitive()
                    Text("· \(checklist.done)/\(checklist.total)", bundle: .module)
                        .monospacedDigit()
                        .fixedSize()
                }
            } else {
                Text("Steps done · tap ○ to complete", bundle: .module)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .hiddenInPlace(isDone)
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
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
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale

    let task: TaskWidgetItem
    let destination: URL?
    let focused: Bool
    let isNext: Bool
    let allowStart: Bool
    let showsQuadrant: Bool
    let compact: Bool
    let usesColor: Bool
    var due: TaskWidgetRowDue?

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
                    .hiddenInPlace(task.isDone)
            }
        }
    }

    @ViewBuilder
    private var title: some View {
        if let due, let deadline = task.displayDeadline(calendar: calendar),
           due.showsCalendarDate || task.isOverdue(at: due.date, calendar: calendar) {
            let isToday = calendar.isDate(deadline, inSameDayAs: due.date)
            let day = PlanningFormatting.taskDayLabel(
                deadline, relativeTo: due.date, calendar: calendar, locale: locale,
                showsCalendarDate: due.showsCalendarDate
            )
            let time = PlanningFormatting.taskTimeLabel(deadline, calendar: calendar, locale: locale)
            let fullStamp = task.isDueAllDay ? day : "\(day) \(time)"
            let shortStamp = isToday && !task.isDueAllDay ? time : day
            let overdue = task.isOverdue(at: due.date, calendar: calendar)

            ViewThatFits(in: .horizontal) {
                rowLabel(stamp: fullStamp, overdue: overdue)
                if fullStamp != shortStamp {
                    rowLabel(stamp: shortStamp, overdue: overdue)
                }
                rowLabel()
            }
        } else {
            rowLabel()
        }
    }

    private func rowLabel(stamp: String? = nil, overdue: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: task.title)
                .font((compact ? Font.caption2 : .caption).weight(isNext ? .semibold : .regular))
                .foregroundStyle(.primary)
                .widgetTaskTitle(isDone: task.isDone)
                .lineLimit(1)
                .fixedSize(horizontal: stamp != nil, vertical: false)
                .frame(maxWidth: .infinity, alignment: .leading)
                .privacySensitive()
            if focused {
                Image(systemName: "scope")
                    .font(.caption2)
                    .foregroundStyle(usesColor ? YishiPalette.focus : .primary)
                    .widgetAccentable()
                    .accessibilityLabel(Text("Focusing", bundle: .module))
            }
            if let stamp {
                Text(verbatim: stamp)
                    .font(.caption2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(overdue && usesColor && !task.isDone ? YishiPalette.focus : .secondary)
                    .fixedSize()
            }
            if showsQuadrant {
                TaskWidgetQuadrantDot(quadrant: task.quadrant, usesColor: usesColor)
            }
        }
        .contentShape(Rectangle())
    }
}

struct TaskWidgetRowDue {
    let date: Date
    let showsCalendarDate: Bool
}

struct TaskWidgetEffort: View {
    let task: TaskWidgetItem
    let focusing: Bool
    let usesColor: Bool
    var diameter: CGFloat = 6

    var body: some View {
        let pips = task.effort.enumerated().map { index, kind in
            EffortPip(id: index, kind: kind == .active && !focusing ? .completed : kind)
        }
        let regular = dots(pips, diameter: diameter, spacing: 4, limit: 12)
        ViewThatFits(in: .horizontal) {
            regular
            dots(pips, diameter: 5, spacing: 2, limit: 8)
            dots(pips, diameter: 5, spacing: 2, limit: 4)
        }
        .opacity(task.isDone ? 0.45 : 1)
        .accessibilityRepresentation {
            Text("Focus sessions", bundle: .module)
                .accessibilityValue(regular.effortAccessibilityValue)
        }
    }

    private func dots(_ pips: [EffortPip], diameter: CGFloat, spacing: CGFloat, limit: Int) -> TaskEffortDots {
        TaskEffortDots(
            pips: pips, ink: usesColor ? YishiPalette.focus : .primary,
            activeInk: usesColor ? YishiPalette.focus : .primary,
            remainingInk: usesColor ? YishiPalette.taskEffortRemainingInk : .secondary,
            diameter: diameter, spacing: spacing, limit: limit
        )
    }
}
