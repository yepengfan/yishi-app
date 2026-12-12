import SwiftUI
import YishiCore

struct TaskDueSubtitle: View {
    let task: TaskItem
    let now: Date
    let urgent: Bool
    let estimatedMinutes: Int
    var showsCalendarDate = false

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if let date = task.displayDeadline(calendar: calendar), let recurrence = task.recurrence {
                let label = TaskRepeatFormatting.label(for: recurrence, calendar: calendar, locale: locale)
                ViewThatFits(in: .horizontal) {
                    repeatingLine(date, label: label, showsLabel: true)
                    repeatingLine(date, label: label, showsLabel: false)
                    repeatingLine(date, label: label, showsLabel: false, compactEstimate: true)
                    VStack(alignment: .leading, spacing: 2) {
                        flexibleDueDate(date)
                        HStack(spacing: 4) {
                            separator
                            repeatLabel(label, showsLabel: false)
                            separator
                            Text(duration)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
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

    private var duration: String {
        PlanningFormatting.durationLabel(minutes: estimatedMinutes)
    }

    private func repeatingLine(_ date: Date, label: String, showsLabel: Bool, compactEstimate: Bool = false) -> some View {
        HStack(spacing: showsLabel ? 4 : 2) {
            dueDate(date)
            separator
            repeatLabel(label, showsLabel: showsLabel)
            separator
            Text(compactEstimate ? FocusText.compactMinutes(max(1, estimatedMinutes), locale: locale) : duration)
                .accessibilityLabel(duration)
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
            Text(dayLabel(date))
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

    private func dayLabel(_ date: Date) -> String {
        if showsCalendarDate {
            let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                .month(.abbreviated).day()
            return date.formatted(calendar.isDate(date, equalTo: now, toGranularity: .year) ? style : style.year())
        }
        return PlanningFormatting.taskDayLabel(date, relativeTo: now, calendar: calendar, locale: locale)
    }
}
