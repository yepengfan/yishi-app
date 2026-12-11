import Foundation
import YishiCore

extension TaskRepeatPreset {
    var localizedTitle: String {
        switch self {
        case .never: String(localized: "Never", bundle: .module)
        case .daily: String(localized: "task-repeat.daily", defaultValue: "Daily", bundle: .module)
        case .weekdays: String(localized: "Weekdays", bundle: .module)
        case .weekends: String(localized: "Weekends", bundle: .module)
        case .weekly: String(localized: "task-repeat.weekly", defaultValue: "Weekly", bundle: .module)
        case .biweekly: String(localized: "Biweekly", bundle: .module)
        case .monthly: String(localized: "Monthly", bundle: .module)
        case .everyThreeMonths: String(localized: "Every 3 Months", bundle: .module)
        case .everySixMonths: String(localized: "Every 6 Months", bundle: .module)
        case .yearly: String(localized: "Yearly", bundle: .module)
        case .custom: String(localized: "Custom", bundle: .module)
        }
    }
}

extension TaskRepeatFrequency {
    var localizedTitle: String {
        switch self {
        case .day: TaskRepeatPreset.daily.localizedTitle
        case .week: TaskRepeatPreset.weekly.localizedTitle
        case .month: TaskRepeatPreset.monthly.localizedTitle
        case .year: TaskRepeatPreset.yearly.localizedTitle
        }
    }

    func intervalLabel(_ count: Int) -> String {
        switch self {
        case .day: String(localized: "Every \(count) days", bundle: .module)
        case .week: String(localized: "Every \(count) weeks", bundle: .module)
        case .month: String(localized: "Every \(count) months", bundle: .module)
        case .year: String(localized: "Every \(count) years", bundle: .module)
        }
    }
}

enum TaskRepeatFormatting {
    enum WeekdayStyle { case narrow, short, wide }

    static let calendarWeekdays: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]

    static func weekdays(calendar: Calendar) -> [Locale.Weekday] {
        let start = calendar.firstWeekday - 1
        return Array(calendarWeekdays[start...] + calendarWeekdays[..<start])
    }

    static func weekday(_ day: Locale.Weekday, locale: Locale, style: WeekdayStyle) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let symbols = switch style {
        case .narrow: calendar.veryShortStandaloneWeekdaySymbols
        case .short: calendar.shortStandaloneWeekdaySymbols
        case .wide: calendar.standaloneWeekdaySymbols
        }
        return calendarWeekdays.firstIndex(of: day).map { symbols[$0] } ?? day.rawValue
    }

    static func ordinal(_ value: Int, locale: Locale) -> String {
        if value == -1 { return String(localized: "Last", bundle: .module) }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .ordinal
        return formatter.string(from: NSNumber(value: value)) ?? value.formatted()
    }

    static func label(for schedule: TaskRecurrenceSchedule, calendar: Calendar, locale: Locale) -> String {
        let rule = schedule.rule
        guard rule.preset == .custom else { return rule.preset.localizedTitle }
        let interval = rule.interval == 1 ? rule.frequency.localizedTitle : rule.frequency.intervalLabel(rule.interval)
        switch rule.frequency {
        case .week:
            let names = weekdays(calendar: calendar).filter(rule.weekdays.contains)
                .map { weekday($0, locale: locale, style: .short) }
            guard !names.isEmpty else { return interval }
            let days = names.formatted(.list(type: .and, width: .short).locale(locale))
            return String(localized: "Every \(rule.interval) weeks on \(days)", bundle: .module)
        case .month:
            let pattern = switch rule.monthPattern {
            case .each:
                String(localized: "Day \(schedule.anchorDayOfMonth)", bundle: .module)
            case .lastDay:
                String(localized: "On the last day", bundle: .module)
            case .nthWeekday(let position, let day):
                String(localized: "On the \(ordinal(position, locale: locale)) \(weekday(day, locale: locale, style: .wide))",
                       bundle: .module)
            }
            return String(localized: "\(interval), \(pattern)", bundle: .module)
        case .day, .year:
            return interval
        }
    }
}
