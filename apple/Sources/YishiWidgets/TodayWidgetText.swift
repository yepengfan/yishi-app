import SwiftUI
import YishiCore
import YishiUI

/// The Today widget's count and time as text. The catalog owns the plural and the word order.
struct TodayWidgetText {
    let day: ScheduleDay
    let locale: Locale

    private var completed: Int { day.completedPomodoros }
    var shortTime: String { ScheduleFormatting.duration(day.spentSeconds, width: .narrow, locale: locale) }

    /// Only the number gets the large type.
    func count(size: CGFloat, unit: Font) -> AttributedString {
        var label = AttributedString(count)
        label.font = unit.weight(.medium)
        if let number = label.range(of: completed.formatted(.number.locale(locale))) {
            label[number].font = .system(size: size, weight: .semibold)
        }
        return label
    }

    /// The Lock Screen line from the longest to the shortest. The time goes first, the count always stays.
    var lines: [String] {
        day.focus.isEmpty ? [noFocus] : [string("\(completed) focus sessions · \(shortTime)"), count]
    }

    func spoken(isInProgress: Bool) -> String {
        guard !day.focus.isEmpty else { return noFocus }
        let time = ScheduleFormatting.duration(day.spentSeconds, width: .wide, locale: locale)
        return isInProgress
            ? string("Today: \(completed) focus sessions, \(time) in total, one in progress")
            : string("Today: \(completed) focus sessions, \(time) in total")
    }

    var noFocus: String { string("No focus yet today") }
    private var count: String { string("\(completed) focus sessions") }

    private func string(_ value: String.LocalizationValue) -> String {
        String(localized: LocalizedStringResource(value, locale: locale, bundle: .atURL(Bundle.module.bundleURL)))
    }
}
