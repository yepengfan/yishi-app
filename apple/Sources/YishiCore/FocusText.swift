import Foundation

public enum FocusText {
    public static func minutes(_ minutes: Int, locale: Locale? = nil) -> String {
        var resource = LocalizedStringResource("\(minutes) minutes", bundle: .atURL(Bundle.module.bundleURL))
        if let locale {
            resource.locale = locale
        }
        return String(localized: resource)
    }

    public static func compactMinutes(_ minutes: Int, locale: Locale = .autoupdatingCurrent) -> String {
        Duration.seconds(min(Int64.max / 60, Int64(max(0, minutes))) * 60).formatted(
            .units(allowed: [.hours, .minutes], width: .narrow, maximumUnitCount: 2).locale(locale)
        )
    }

    public static func time(_ date: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        date.formatted(Date.FormatStyle(
            date: .omitted,
            time: .shortened,
            locale: calendar.locale ?? .autoupdatingCurrent,
            calendar: calendar,
            timeZone: calendar.timeZone
        ))
    }

    public static func day(_ date: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        date.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).month(.defaultDigits).day())
    }

    public static func timeRange(_ start: Date, _ end: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        var style = Date.IntervalFormatStyle().hour().minute()
        style.locale = calendar.locale ?? .autoupdatingCurrent
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return style.format(start..<end)
    }

    public static func clock(seconds: Int, showHours: Bool) -> String {
        let pattern: Duration.TimeFormatStyle.Pattern = showHours
            ? .hourMinuteSecond
            : .minuteSecond(padMinuteToLength: 2)
        return Duration.seconds(seconds).formatted(.time(pattern: pattern))
    }

    public static func budgetProgress(spent: Int, target: Int) -> String {
        String(localized: "\(compactMinutes(spent)) / \(compactMinutes(target))", bundle: .module)
    }
}
