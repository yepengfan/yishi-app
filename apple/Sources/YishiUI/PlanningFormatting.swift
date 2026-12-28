import Foundation
import YishiCore

/// Concise zero-DateFormatter formatting helpers for Planning radar callouts, rows, and add/edit previews.
public enum PlanningFormatting {
    public static func taskDayLabel(
        _ date: Date, relativeTo now: Date, calendar: Calendar, locale: Locale, showsCalendarDate: Bool = false
    ) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        let monthDay = style.month(.abbreviated).day()
        if showsCalendarDate {
            return date.formatted(calendar.isDate(date, equalTo: now, toGranularity: .year) ? monthDay : monthDay.year())
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date))
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        switch days.day ?? -1 {
        case 0:
            return String(localized: LocalizedStringResource("Today", locale: locale, bundle: bundle))
        case 1:
            return String(localized: LocalizedStringResource("Tomorrow", locale: locale, bundle: bundle))
        case 2...6:
            return date.formatted(style.weekday(.abbreviated))
        default:
            return date.formatted(calendar.isDate(date, equalTo: now, toGranularity: .year) ? monthDay : monthDay.year())
        }
    }

    public static func laterSectionTitle(count: Int, locale: Locale) -> String {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        return String(localized: LocalizedStringResource("Later · \(count)", locale: locale, bundle: bundle))
    }

    public static func todaySectionTitle(count: Int, locale: Locale) -> String {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        return String(localized: LocalizedStringResource("Today · \(count)", locale: locale, bundle: bundle))
    }

    public static func taskTimeLabel(_ date: Date, calendar: Calendar, locale: Locale) -> String {
        var calendar = calendar
        calendar.locale = locale
        return FocusText.time(date, calendar: calendar)
    }

    static func deadlineLabel(for task: TaskItem, relativeTo now: Date) -> String {
        let calendar = Calendar.current
        guard let deadline = task.effectiveDeadline(calendar: calendar),
              let day = task.displayDeadline(calendar: calendar) else {
            return String(localized: "No deadline", bundle: .module)
        }
        let seconds = deadline.timeIntervalSince(now)
        if seconds <= 0 {
            return String(localized: "Overdue", bundle: .module)
        }

        if calendar.isDate(day, inSameDayAs: now) {
            if task.isDueAllDay { return String(localized: "Due today", bundle: .module) }
            return String(localized: "Due today at \(FocusText.time(deadline, calendar: calendar))", bundle: .module)
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(day, inSameDayAs: tomorrow) {
            if task.isDueAllDay { return String(localized: "Due tomorrow", bundle: .module) }
            return String(localized: "Due tomorrow at \(FocusText.time(deadline, calendar: calendar))", bundle: .module)
        }
        let days = max(1, Int(ceil(seconds / 86_400)))
        if !task.isDueAllDay && days <= 10 {
            return String(localized: "Due in \(days) days", bundle: .module)
        }
        return String(localized: "Due \(FocusText.day(day, calendar: calendar))", bundle: .module)
    }

    static func durationLabel(minutes: Int) -> String {
        String(localized: "About \(FocusText.compactMinutes(max(1, minutes)))", bundle: .module)
    }

    static func actualDurationLabel(minutes: Double) -> String {
        let rounded = Int(minutes.rounded())
        return rounded > 0 ? String(localized: "Actual: \(FocusText.compactMinutes(rounded))", bundle: .module) : String(localized: "No time logged", bundle: .module)
    }

    static func completedAtLabel(for completedAt: Date?, relativeTo now: Date) -> String {
        guard let completedAt else { return String(localized: "Completed", bundle: .module) }
        let elapsed = now.timeIntervalSince(completedAt)
        if elapsed < 120 {
            return String(localized: "Just now", bundle: .module)
        }

        let calendar = Calendar.current
        if calendar.isDate(completedAt, inSameDayAs: now) {
            let time = FocusText.time(completedAt, calendar: calendar)
            return String(localized: "Today at \(time)", bundle: .module)
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(completedAt, inSameDayAs: yesterday) {
            return String(localized: "Yesterday", bundle: .module)
        }
        return FocusText.day(completedAt, calendar: calendar)
    }

    static func importanceTier(for score: Double) -> TaskImportancePreset {
        if score >= 0.75 { return .core }
        return score >= TaskItem.importanceThreshold ? .important : .normal
    }

    static func importanceTierLabel(for score: Double) -> String {
        switch importanceTier(for: score) {
        case .core: String(localized: "Critical", bundle: .module)
        case .important: String(localized: "Important", bundle: .module)
        case .normal: String(localized: "Normal priority", bundle: .module)
        }
    }

    static func quadrantPreviewLabel(for quadrant: EisenhowerQuadrant) -> String {
        switch quadrant {
        case .q1: String(localized: "Q1 · At risk", bundle: .module)
        case .q2: String(localized: "Q2 · On track", bundle: .module)
        case .q3: String(localized: "Q3 · Due soon", bundle: .module)
        case .q4: String(localized: "Q4 · Later", bundle: .module)
        }
    }

    static func nextKicker(for evaluation: PlannedTaskEvaluation) -> String {
        if evaluation.slackStatus == .overdue {
            return String(localized: "Next #1 · Overdue", bundle: .module)
        }
        return switch evaluation.quadrant {
        case .q1: String(localized: "Next #1 · At risk", bundle: .module)
        case .q2: String(localized: "Next #1 · Q2 on track", bundle: .module)
        case .q3: String(localized: "Next #1 · Due soon", bundle: .module)
        case .q4: String(localized: "Next #1 · Top choice", bundle: .module)
        }
    }

    /// A repeating task names its next date instead of its title.
    static func completedMessage(_ notice: CompletedTaskUndoNotice, now: Date, calendar: Calendar, locale: Locale) -> String {
        guard let deadline = notice.nextDueDate else {
            return String(localized: "Completed “\(notice.taskTitle)”", bundle: .module)
        }
        let date = notice.nextDueAllDay ? TaskItem.localDate(forEncodedAllDay: deadline, calendar: calendar) : deadline
        let day = taskDayLabel(date, relativeTo: now, calendar: calendar, locale: locale)
        let next = notice.nextDueAllDay ? day : "\(day) \(taskTimeLabel(date, calendar: calendar, locale: locale))"
        return String(localized: "Completed · Next \(next)", bundle: .module)
    }
}
