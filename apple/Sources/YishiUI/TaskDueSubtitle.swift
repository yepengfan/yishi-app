import SwiftUI
import YishiCore

struct TaskDueSubtitle: View {
    let task: TaskItem
    let now: Date
    let urgent: Bool
    let estimatedMinutes: Int
    /// The progress of a started task, which takes the place of the estimate.
    var dots: TaskEffortDots?
    /// Off where the day stands above the row, so a whole-day task shows no date at all.
    var showsDay = true
    var showsOverdue = false

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if let date = task.displayDeadline(calendar: calendar), let recurrence = task.recurrence {
                let label = TaskRepeatFormatting.label(for: recurrence, calendar: calendar, locale: locale)
                ViewThatFits(in: .horizontal) {
                    repeatingLine(date, label: label, showsLabel: true)
                    repeatingLine(date, label: label, showsLabel: false)
                    repeatingLine(date, label: label, showsLabel: false, compactEstimate: true)
                    repeatingFallback(date, label: label)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if showsDue, let date = task.displayDeadline(calendar: calendar) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        dueDate(date)
                        effort(showsSeparator: true)
                    }
                    .fixedSize()
                    VStack(alignment: .leading, spacing: 2) {
                        flexibleDueDate(date)
                        effort()
                    }
                }
            } else {
                effort()
            }
        }
        .foregroundStyle(.secondary)
        .monospacedDigit()
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Without its day a whole-day task has only its reminder to show.
    private var showsDue: Bool { showsDay || !task.isDueAllDay || task.reminder != nil }

    private var separator: some View {
        Text("·").fixedSize().accessibilityHidden(true)
    }

    /// The dots stand on their own after the date. The time follows a separator.
    @ViewBuilder
    private func effort(showsSeparator: Bool = false, compact: Bool = false) -> some View {
        if let dots {
            dots
                .accessibilityHidden(true)
                .padding(.leading, showsSeparator ? 4 : 0)
        } else {
            if showsSeparator { separator }
            Text(compact ? FocusText.compactMinutes(max(1, estimatedMinutes), locale: locale) : duration)
                .accessibilityLabel(duration)
        }
    }

    private var duration: String {
        PlanningFormatting.durationLabel(minutes: estimatedMinutes)
    }

    private func repeatingLine(_ date: Date, label: String, showsLabel: Bool, compactEstimate: Bool = false) -> some View {
        repeatingMetadata(date, label: label, showsLabel: showsLabel, compactEstimate: compactEstimate)
            .fixedSize(horizontal: true, vertical: false)
    }

    private func repeatingMetadata(
        _ date: Date, label: String, showsLabel: Bool, compactEstimate: Bool, showsSeparators: Bool = true
    ) -> some View {
        HStack(spacing: showsLabel || !showsSeparators ? 4 : 2) {
            if showsDue {
                dueDate(date)
                if showsSeparators { separator }
            }
            repeatLabel(label, showsLabel: showsLabel)
            effort(showsSeparator: showsSeparators, compact: compactEstimate)
        }
        .lineLimit(1)
    }

    private var usesCompactRepeatFallback: Bool {
        #if os(macOS)
        !dynamicTypeSize.isAccessibilitySize
        #else
        false
        #endif
    }

    @ViewBuilder
    private func repeatingFallback(_ date: Date, label: String) -> some View {
        if usesCompactRepeatFallback && dots == nil {
            repeatingMetadata(date, label: label, showsLabel: false, compactEstimate: true, showsSeparators: false)
                .minimumScaleFactor(0.8)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                if showsDue { flexibleDueDate(date) }
                HStack(spacing: 4) {
                    if dots == nil, showsDue { separator }
                    repeatLabel(label, showsLabel: false)
                    effort(showsSeparator: true)
                }
            }
        }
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
            if showsOverdue {
                Text("Overdue", bundle: .module)
            }
            if showsDay { Text(dayLabel(date)) }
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
        PlanningFormatting.taskDayLabel(date, relativeTo: now, calendar: calendar, locale: locale)
    }
}

extension TaskDueSubtitle {
    /// The line of an open task on Tasks and in the Mac menu bar.
    init(evaluation: PlannedTaskEvaluation, now: Date, dots: TaskEffortDots?, showsDay: Bool = true) {
        self.init(
            task: evaluation.task, now: now, urgent: evaluation.isUrgent,
            estimatedMinutes: evaluation.estimate.activeEstimateMinutes, dots: dots,
            showsDay: showsDay, showsOverdue: evaluation.slackStatus == .overdue
        )
    }
}
