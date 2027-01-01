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

    /// The chosen date on the button of the date menu.
    static func dueValue(of due: DueChoice, now: Date, calendar: Calendar, locale: Locale) -> String {
        guard let date = due.date else {
            let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
            return String(localized: LocalizedStringResource("No date", locale: locale, bundle: bundle))
        }
        let day = taskDayLabel(date, relativeTo: now, calendar: calendar, locale: locale)
        return due.isAllDay ? day : "\(day) \(taskTimeLabel(date, calendar: calendar, locale: locale))"
    }

    /// An item of the date menu. A day shows the time that the task keeps there.
    static func dueOption(_ day: DueChoice.Day, of due: DueChoice, now: Date, calendar: Calendar, locale: Locale) -> String {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        let title = switch day {
        case .none: LocalizedStringResource("No date", locale: locale, bundle: bundle)
        case .today: LocalizedStringResource("Today", locale: locale, bundle: bundle)
        case .tomorrow: LocalizedStringResource("Tomorrow", locale: locale, bundle: bundle)
        case .nextMonday: LocalizedStringResource("Next Monday", locale: locale, bundle: bundle)
        case .other where due.date != nil && due.isAllDay:
            LocalizedStringResource("Other Date…", locale: locale, bundle: bundle)
        case .other: LocalizedStringResource("Other Date and Time…", locale: locale, bundle: bundle)
        }
        guard !due.isAllDay, let date = due.date(choosing: day, now: now, calendar: calendar) else {
            return String(localized: title)
        }
        return "\(String(localized: title)) \(taskTimeLabel(date, calendar: calendar, locale: locale))"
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

    /// The title of a day on the Later and the Completed page.
    static func dayTitle(_ day: Date, relativeTo now: Date, calendar: Calendar) -> String {
        let locale = calendar.locale ?? .autoupdatingCurrent
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        if calendar.isDate(day, inSameDayAs: now) {
            return String(localized: LocalizedStringResource("Today", locale: locale, bundle: bundle))
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(day, inSameDayAs: yesterday) {
            return String(localized: LocalizedStringResource("Yesterday", locale: locale, bundle: bundle))
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(day, inSameDayAs: tomorrow) {
            return String(localized: LocalizedStringResource("Tomorrow", locale: locale, bundle: bundle))
        }
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .month(.abbreviated).day().weekday(.abbreviated)
        return day.formatted(calendar.isDate(day, equalTo: now, toGranularity: .year) ? style : style.year())
    }

    /// The time of completion and the measured time, when there is any.
    static func completedDetail(of task: CompletedTask, calendar: Calendar) -> String {
        let locale = calendar.locale ?? .autoupdatingCurrent
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        var parts = task.completedAt.map { [FocusText.time($0, calendar: calendar)] } ?? []
        if task.actualMinutes > 0 {
            let duration = FocusText.compactMinutes(task.actualMinutes, locale: locale)
            parts.append(String(localized: LocalizedStringResource("Actual: \(duration)", locale: locale, bundle: bundle)))
        }
        return parts.joined(separator: " · ")
    }

    static func importanceTier(for score: Double) -> TaskImportancePreset {
        if score >= 0.75 { return .core }
        return score >= TaskItem.importanceThreshold ? .important : .normal
    }

    static func importanceTierLabel(for score: Double) -> String {
        switch importanceTier(for: score) {
        case .core: String(localized: "Critical", bundle: .module)
        case .important: String(localized: "Important", bundle: .module)
        case .normal: String(localized: "Normal", bundle: .module)
        }
    }

    static func urgencyLabel(isUrgent: Bool, locale: Locale = .autoupdatingCurrent) -> String {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        return String(localized: isUrgent
            ? LocalizedStringResource("Urgent", locale: locale, bundle: bundle)
            : LocalizedStringResource("On track", locale: locale, bundle: bundle))
    }

    /// The word for one row of the radar.
    public static func importanceLabel(isImportant: Bool, locale: Locale = .autoupdatingCurrent) -> String {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        return String(localized: isImportant
            ? LocalizedStringResource("Important", locale: locale, bundle: bundle)
            : LocalizedStringResource("Normal", locale: locale, bundle: bundle))
    }

    /// What VoiceOver says for the place and color of a task on the radar, in the list and in the widget.
    public static func priorityLabel(for quadrant: EisenhowerQuadrant, locale: Locale = .autoupdatingCurrent) -> String {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        let importance = importanceLabel(isImportant: quadrant.isImportant, locale: locale)
        let urgency = urgencyLabel(isUrgent: quadrant.isUrgent, locale: locale)
        return String(localized: LocalizedStringResource("\(importance), \(urgency)", locale: locale, bundle: bundle))
    }

    /// The line in the small New Task sheet about the place of the new task.
    static func quickAddPlace(_ place: QuickAddDraft.Place, locale: Locale = .autoupdatingCurrent) -> String {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        let state = place.isOverdue
            ? String(localized: LocalizedStringResource("Overdue", locale: locale, bundle: bundle))
            : urgencyLabel(isUrgent: place.isUrgent, locale: locale)
        let duration = FocusText.compactMinutes(place.minutes, locale: locale)
        let line = switch place.section {
        case .undated:
            LocalizedStringResource("Goes to \(state), about \(duration)", locale: locale, bundle: bundle)
        case .today:
            LocalizedStringResource("Goes to Today, \(state), about \(duration)", locale: locale, bundle: bundle)
        case .later:
            LocalizedStringResource("Goes to Later, \(state), about \(duration)", locale: locale, bundle: bundle)
        }
        return String(localized: line)
    }

    static func radarLineSummary(_ evaluations: [PlannedTaskEvaluation], locale: Locale = .autoupdatingCurrent) -> String {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        let urgent = evaluations.count(where: \.isUrgent)
        return String(localized: LocalizedStringResource(
            "Radar: Urgent: \(urgent), On track: \(evaluations.count - urgent)", locale: locale, bundle: bundle
        ))
    }

    static func urgencyCount(
        _ evaluations: [PlannedTaskEvaluation], isUrgent: Bool, locale: Locale = .autoupdatingCurrent
    ) -> String {
        urgencyCount(evaluations.count { $0.isUrgent == isUrgent }, isUrgent: isUrgent, locale: locale)
    }

    /// The word and number of one side of the radar on iPad and Mac and in the quadrant widget.
    public static func urgencyCount(_ count: Int, isUrgent: Bool, locale: Locale = .autoupdatingCurrent) -> String {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        return String(localized: isUrgent
            ? LocalizedStringResource("Urgent \(count)", locale: locale, bundle: bundle)
            : LocalizedStringResource("On track \(count)", locale: locale, bundle: bundle))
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
