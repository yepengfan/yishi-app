import SwiftUI
import YishiCore

struct TaskDueSubtitle: View {
    let task: TaskItem
    let now: Date
    let urgent: Bool
    let duration: String

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if let date = task.displayDeadline(calendar: calendar) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        dueDate(date)
                        Text("·").accessibilityHidden(true)
                        repeatAndDuration
                    }
                    .fixedSize()
                    VStack(alignment: .leading, spacing: 2) {
                        ViewThatFits(in: .horizontal) {
                            dueDate(date).fixedSize()
                            dueDate(date, stacked: true)
                        }
                        repeatAndDuration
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

    private var repeatAndDuration: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                if let recurrence = task.recurrence {
                    repeatLabel(recurrence)
                    Text("·").accessibilityHidden(true)
                }
                Text(duration)
            }
            .fixedSize()
            VStack(alignment: .leading, spacing: 2) {
                if let recurrence = task.recurrence {
                    repeatLabel(recurrence)
                }
                Text(duration)
            }
        }
    }

    private func repeatLabel(_ recurrence: TaskRecurrenceSchedule) -> some View {
        Label {
            Text(TaskRepeatFormatting.label(for: recurrence, calendar: calendar, locale: locale))
        } icon: {
            Image(systemName: "repeat")
        }
    }

    private func dueDate(_ date: Date, stacked: Bool = false) -> some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 3))
        return layout {
            Text(dayLabel(date))
            if !task.isDueAllDay {
                Text(date, format: .dateTime.hour().minute())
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
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date))
        switch days.day ?? -1 {
        case 0: return String(localized: "Today", bundle: .module)
        case 1: return String(localized: "Tomorrow", bundle: .module)
        case 2...6: return date.formatted(.dateTime.weekday(.abbreviated))
        default: return date.formatted(.dateTime.month(.abbreviated).day())
        }
    }
}
