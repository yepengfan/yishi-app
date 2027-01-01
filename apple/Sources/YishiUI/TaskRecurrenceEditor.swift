import SwiftUI
import YishiCore

struct TaskRecurrenceEditor: View {
    private enum MonthlyChoice: Hashable {
        case each, lastDay, nth
    }

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Binding var rule: TaskRepeatRule
    let dueDay: Date

    var body: some View {
        Picker(selection: $rule.preset) {
            ForEach(TaskRepeatPreset.allCases, id: \.self) { preset in
                Text(preset.localizedTitle).tag(preset)
            }
        } label: {
            TaskFormLabel(title: Text("Repeat", bundle: .module), symbol: "repeat")
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("task-repeat-picker")

        if rule.preset == .custom {
            customControls
        }

        if rule.preset != .never {
            endControls
        }
    }

    private var customControls: some View {
        Group {
            Picker(selection: $rule.frequency) {
                ForEach(TaskRepeatFrequency.allCases, id: \.self) { frequency in
                    Text(frequency.localizedTitle).tag(frequency)
                }
            } label: {
                TaskFormLabel(title: Text("Frequency", bundle: .module))
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("task-repeat-frequency")

            LabeledContent {
                let value = rule.frequency.intervalValue(rule.interval, locale: locale)
                HStack {
                    Text(value).monospacedDigit().accessibilityHidden(true)
                    Stepper(value: $rule.interval, in: 1...999) { Text("Every", bundle: .module) }
                        .labelsHidden()
                        .accessibilityValue(value)
                        .accessibilityIdentifier("task-repeat-interval")
                }
            } label: {
                TaskFormLabel(title: Text("Every", bundle: .module))
            }

            if rule.frequency == .week {
                weekdayControls
            }
            if rule.frequency == .month {
                monthlyControls
            }
        }
    }

    private var weekdayControls: some View {
        let days = TaskRepeatFormatting.weekdays(calendar: calendar)
        return LabeledContent {
            ViewThatFits(in: .horizontal) {
                weekdayButtons(days)
                VStack(alignment: .trailing, spacing: 4) {
                    weekdayButtons(Array(days.prefix(4)))
                    weekdayButtons(Array(days.suffix(3)))
                }
            }
        } label: {
            TaskFormLabel(title: Text("Days of the Week", bundle: .module))
        }
    }

    private func weekdayButtons(_ days: [Locale.Weekday]) -> some View {
        HStack(spacing: 4) {
            ForEach(days, id: \.self) { day in
                Toggle(isOn: weekdaySelection(day)) {
                    Text(TaskRepeatFormatting.weekday(day, locale: locale, style: .narrow))
                }
                .toggleStyle(.button)
                .controlSize(.small)
                .accessibilityLabel(TaskRepeatFormatting.weekday(day, locale: locale, style: .wide))
                .accessibilityIdentifier("task-repeat-weekday-\(day.rawValue)")
            }
        }
        .fixedSize()
    }

    private func weekdaySelection(_ day: Locale.Weekday) -> Binding<Bool> {
        Binding {
            rule.weekdays.isEmpty ? day == dueWeekday : rule.weekdays.contains(day)
        } set: { selected in
            var days = rule.weekdays.isEmpty ? [dueWeekday] : rule.weekdays
            if selected { days.insert(day) } else if days.count > 1 { days.remove(day) }
            rule.weekdays = days
        }
    }

    private var dueWeekday: Locale.Weekday {
        TaskRepeatFormatting.calendarWeekdays[calendar.component(.weekday, from: dueDay) - 1]
    }

    private var monthlyControls: some View {
        Group {
            Picker(selection: monthlyChoice) {
                Text("Each \(calendar.component(.day, from: dueDay))", bundle: .module).tag(MonthlyChoice.each)
                Text("On the last day", bundle: .module).tag(MonthlyChoice.lastDay)
                Text("On the…", bundle: .module).tag(MonthlyChoice.nth)
            } label: {
                TaskFormLabel(title: Text("Monthly Pattern", bundle: .module))
            }
            .pickerStyle(.menu)
            .monospacedDigit()
            .accessibilityIdentifier("task-repeat-month-pattern")
            if case .nthWeekday(let ordinal, let day) = rule.monthPattern {
                nthWeekdayControls(ordinal, day: day)
            }
        }
    }

    private var monthlyChoice: Binding<MonthlyChoice> {
        Binding {
            switch rule.monthPattern {
            case .each: .each
            case .lastDay: .lastDay
            case .nthWeekday: .nth
            }
        } set: { choice in
            rule.monthPattern = switch choice {
            case .each: .each
            case .lastDay: .lastDay
            case .nth: .nthWeekday(calendar.component(.weekdayOrdinal, from: dueDay), dueWeekday)
            }
        }
    }

    private func nthWeekdayControls(_ ordinal: Int, day: Locale.Weekday) -> some View {
        Group {
            Picker(selection: Binding(get: { ordinal }, set: { rule.monthPattern = .nthWeekday($0, day) })) {
                ForEach([1, 2, 3, 4, 5, -1], id: \.self) { value in
                    Text(TaskRepeatFormatting.ordinal(value, locale: locale)).tag(value)
                }
            } label: {
                TaskFormLabel(title: Text("Week of the Month", bundle: .module))
            }
            Picker(selection: Binding(get: { day }, set: { rule.monthPattern = .nthWeekday(ordinal, $0) })) {
                ForEach(TaskRepeatFormatting.weekdays(calendar: calendar), id: \.self) { value in
                    Text(TaskRepeatFormatting.weekday(value, locale: locale, style: .wide)).tag(value)
                }
            } label: {
                TaskFormLabel(title: Text("Day of the Week", bundle: .module))
            }
        }
        .pickerStyle(.menu)
    }

    private var endControls: some View {
        Group {
            Picker(selection: endsOnDate) {
                Text("Never", bundle: .module).tag(false)
                Text("On Date", bundle: .module).tag(true)
            } label: {
                TaskFormLabel(title: Text("End Repeat", bundle: .module))
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("task-repeat-end")

            if rule.endDate != nil {
                DatePicker(selection: endDay, displayedComponents: .date) {
                    TaskFormLabel(title: Text("End Date", bundle: .module))
                }
                .monospacedDigit()
                .accessibilityIdentifier("task-repeat-end-date")
            }
        }
    }

    private var endsOnDate: Binding<Bool> {
        Binding {
            rule.endDate != nil
        } set: { enabled in
            rule.endDate = enabled ? TaskItem.encodedAllDayDeadline(for: dueDay, calendar: calendar) : nil
        }
    }

    private var endDay: Binding<Date> {
        Binding {
            guard let endDate = rule.endDate else { return dueDay }
            return TaskItem.localDate(forEncodedAllDay: endDate, calendar: calendar)
        } set: { date in
            rule.endDate = TaskItem.encodedAllDayDeadline(for: date, calendar: calendar)
        }
    }
}
