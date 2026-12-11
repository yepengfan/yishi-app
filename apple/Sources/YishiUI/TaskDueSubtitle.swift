import SwiftUI
import YishiCore

struct TaskDueSubtitle: View {
    let task: TaskItem
    let now: Date
    let urgent: Bool
    let duration: String

    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if let date = task.displayDeadline(calendar: calendar), let recurrence = task.recurrence {
                let label = TaskRepeatFormatting.label(for: recurrence, calendar: calendar, locale: locale)
                ViewThatFits(in: .horizontal) {
                    repeatingLine(date, label: label, showsLabel: true)
                    repeatingLine(date, label: label, showsLabel: false)
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            flexibleDueDate(date)
                            HStack(spacing: 4) {
                                repeatLabel(label, showsLabel: false)
                                separator
                                Text(duration)
                            }
                        }
                    }
                }
            } else if let date = task.displayDeadline(calendar: calendar) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        dueDate(date)
                        separator
                        Text(duration)
                    }
                    .fixedSize()
                    VStack(alignment: .leading, spacing: 2) {
                        flexibleDueDate(date)
                        Text(duration)
                    }
                }
            } else {
                Text(duration)
            }
        }
        .foregroundStyle(.secondary)
        .monospacedDigit()
        .fixedSize(horizontal: false, vertical: true)
    }

    private var separator: some View {
        Text("·").fixedSize().accessibilityHidden(true)
    }

    private func repeatingLine(_ date: Date, label: String, showsLabel: Bool) -> some View {
        HStack(spacing: 4) {
            dueDate(date)
            separator
            repeatLabel(label, showsLabel: showsLabel)
            separator
            Text(duration)
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func repeatLabel(_ label: String, showsLabel: Bool) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "repeat")
            if showsLabel {
                Text(label)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private func flexibleDueDate(_ date: Date) -> some View {
        ViewThatFits(in: .horizontal) {
            dueDate(date).fixedSize()
            dueDate(date, stacked: true)
        }
    }

    private func dueDate(_ date: Date, stacked: Bool = false) -> some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 3))
        return layout {
            Text(PlanningFormatting.taskDayLabel(date, relativeTo: now, calendar: calendar, locale: locale))
            if !task.isDueAllDay {
                Text(PlanningFormatting.taskTimeLabel(date, calendar: calendar, locale: locale))
                    .fixedSize(horizontal: true, vertical: false)
            }
            if task.reminder != nil {
                Image(systemName: "bell")
                    .accessibilityLabel(Text("Reminder", bundle: .module))
            }
        }
        .foregroundStyle(urgent ? YishiPalette.focus : .secondary)
    }
}
