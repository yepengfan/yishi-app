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

    func intervalLabel(_ count: Int, locale: Locale) -> String {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        if count == 1 {
            let title: LocalizedStringResource = switch self {
            case .day: .init("task-repeat.daily", defaultValue: "Daily", locale: locale, bundle: bundle)
            case .week: .init("task-repeat.weekly", defaultValue: "Weekly", locale: locale, bundle: bundle)
            case .month: .init("Monthly", locale: locale, bundle: bundle)
            case .year: .init("Yearly", locale: locale, bundle: bundle)
            }
            return String(localized: title)
        }
        let title: LocalizedStringResource = switch self {
        case .day: .init("Every \(count) days", locale: locale, bundle: bundle)
        case .week: .init("Every \(count) weeks", locale: locale, bundle: bundle)
        case .month: .init("Every \(count) months", locale: locale, bundle: bundle)
        case .year: .init("Every \(count) years", locale: locale, bundle: bundle)
        }
        return String(localized: title)
    }

    func intervalValue(_ count: Int, locale: Locale) -> String {
        let unit: Calendar.Component = switch self {
        case .day: .day
        case .week: .weekOfMonth
        case .month: .month
        case .year: .year
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        var components = DateComponents()
        components.setValue(count, for: unit)
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.unitsStyle = .full
        return formatter.string(from: components) ?? intervalLabel(count, locale: locale)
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
        let interval = rule.frequency.intervalLabel(rule.interval, locale: locale)
        switch rule.frequency {
        case .week:
            let selected = weekdays(calendar: calendar).filter(rule.weekdays.contains)
            return selected.isEmpty ? interval : weeklyLabel(interval: rule.interval, days: selected, locale: locale)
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

    private static func weeklyLabel(interval: Int, days: [Locale.Weekday], locale: Locale) -> String {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        let chinese = locale.language.languageCode?.identifier == "zh"
        let names = days.map { weekday($0, locale: locale, style: chinese ? .narrow : .short) }
        let list = chinese
            ? names.joined(separator: String(localized: LocalizedStringResource(", ", locale: locale, bundle: bundle)))
            : names.formatted(.list(type: .and, width: .standard).locale(locale))
        let resource: LocalizedStringResource = interval == 1
            ? .init("Weekly on \(list)", locale: locale, bundle: bundle)
            : .init("Every \(interval) weeks on \(list)", locale: locale, bundle: bundle)
        return String(localized: resource)
    }
}
