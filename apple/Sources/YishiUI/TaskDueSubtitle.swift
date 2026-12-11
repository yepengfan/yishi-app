import SwiftUI
import YishiCore

struct TaskDueSubtitle: View {
    let task: TaskItem
    let now: Date
    let urgent: Bool
    let duration: String

    @Environment(\.calendar) private var calendar

    var body: some View {
        HStack(spacing: 4) {
            if let date = task.displayDeadline(calendar: calendar) {
                HStack(spacing: 3) {
                    Text(dayLabel(date))
                    if !task.isDueAllDay {
                        Text(date, format: .dateTime.hour().minute())
                    }
                    if task.reminder != nil {
                        Image(systemName: "bell")
                            .accessibilityLabel(Text("Reminder", bundle: .module))
                    }
                }
                .foregroundStyle(urgent ? YishiPalette.focus : .secondary)
                .fixedSize()
                Text("·").accessibilityHidden(true)
            }
            Text(duration)
        }
        .foregroundStyle(.secondary)
        .monospacedDigit()
        .lineLimit(1)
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
