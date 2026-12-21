import SwiftUI
import WidgetKit
import YishiCore
import YishiUI

public enum TodayWidgetLayout: String, CaseIterable, Sendable {
    case small, medium, large
}

public struct TodayWidgetView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.widgetRenderingMode) private var renderingMode
    private let layout: TodayWidgetLayout
    private let snapshot: TaskWidgetSnapshot
    private let date: Date

    public init(layout: TodayWidgetLayout, snapshot: TaskWidgetSnapshot, date: Date) {
        self.layout = layout
        self.snapshot = snapshot
        self.date = date
    }

    private var usesColor: Bool { renderingMode == .fullColor }

    public var body: some View {
        content
            // Task titles carry their own links. Everything else, including the strip, opens Schedule on today.
            .widgetURL(TaskWidgetLink.schedule)
            .containerBackground(.background, for: .widget)
    }

    @ViewBuilder
    private var content: some View {
        let day = snapshot.scheduleDay(at: date, calendar: calendar)
        switch layout {
        case .small:
            overview(day)
        case .medium:
            GeometryReader { geometry in
                HStack(spacing: 14) {
                    overview(day).frame(width: geometry.size.width * 0.44)
                    Divider()
                    taskList(snapshot.todayTasks(at: date, calendar: calendar), limit: 3, spacing: 10, isCompact: true)
                        .frame(maxHeight: .infinity)
                }
            }
        case .large:
            let tasks = snapshot.todayTasks(at: date, calendar: calendar)
            VStack(alignment: .leading, spacing: 13) {
                VStack(alignment: .leading, spacing: 12) {
                    summary(day)
                        .overlay(alignment: .topTrailing) {
                            if tasks.total > 0 {
                                Text("Tasks done \(tasks.done.count)/\(tasks.total)", bundle: .module)
                                    .font(TodayWidgetFont.detail)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    strip(day)
                }
                Divider()
                taskList(tasks, limit: 4, spacing: 12, isCompact: false)
                    .frame(maxHeight: .infinity, alignment: tasks.total == 0 ? .center : .top)
            }
        }
    }

    private func overview(_ day: ScheduleDay) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            summary(day)
            Spacer(minLength: 4)
            strip(day)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summary(_ day: ScheduleDay) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Today", bundle: .module)
                .font(TodayWidgetFont.label)
                .foregroundStyle(.secondary)
            Text(countLabel(day.completedPomodoros))
                .monospacedDigit()
            Group {
                if day.focus.isEmpty {
                    Text("Nothing yet today", bundle: .module)
                } else {
                    Text(verbatim: ScheduleFormatting.duration(day.spentSeconds, locale: locale))
                }
            }
            .font(TodayWidgetFont.detail)
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityValue(snapshot.focus(at: date) == nil ? Text(verbatim: "") : Text("In progress", bundle: .module))
    }

    /// The catalog owns the plural and the word order. Only the number gets the large type.
    private func countLabel(_ count: Int) -> AttributedString {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        let resource = LocalizedStringResource("\(count) pomodoros", locale: locale, bundle: bundle)
        var label = AttributedString(localized: resource)
        label.font = TodayWidgetFont.unit
        if let number = label.range(of: count.formatted(.number.locale(locale))) {
            label[number].font = TodayWidgetFont.count
        }
        return label
    }

    @ViewBuilder
    private func strip(_ day: ScheduleDay) -> some View {
        if let strip = FocusDayStrip(day: day, now: date, calendar: calendar) {
            FocusDayStripView(strip: strip, usesColor: usesColor)
        }
    }

    @ViewBuilder
    private func taskList(_ tasks: TodayWidgetTasks, limit: Int, spacing: CGFloat, isCompact: Bool) -> some View {
        if tasks.total == 0 {
            Text("No tasks today", bundle: .module)
                .font(TodayWidgetFont.detail)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        } else {
            // Larger text sizes show fewer whole rows instead of clipping the last one.
            ViewThatFits(in: .vertical) {
                ForEach((1...limit).reversed(), id: \.self) { count in
                    rows(tasks, limit: count, spacing: spacing, isCompact: isCompact)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func rows(_ tasks: TodayWidgetTasks, limit: Int, spacing: CGFloat, isCompact: Bool) -> some View {
        let open = tasks.open.prefix(limit)
        let focusID = snapshot.focus(at: date)?.taskID
        let canStart = !isCompact && snapshot.canStart(at: date)
        // Rows keep their place when a timer starts and the play buttons go away.
        let rowHeight: CGFloat = isCompact ? 28 : 32
        return VStack(alignment: .leading, spacing: spacing) {
            ForEach(open) { task in
                TodayWidgetTaskRow(
                    task: task, focusing: focusID == task.id, isCompact: isCompact,
                    play: canStart ? (task.id == open.first?.id ? .filled : .outlined) : nil, usesColor: usesColor
                )
                .frame(minHeight: rowHeight)
            }
            ForEach(tasks.done.prefix(limit - open.count)) { task in
                TodayWidgetDoneRow(task: task, usesColor: usesColor)
                    .frame(minHeight: rowHeight)
            }
        }
    }
}

/// Mac text styles are smaller than their iOS namesakes, so each role names the closest native style.
enum TodayWidgetFont {
    static let count = Font.system(size: 36, weight: .semibold)
    #if os(macOS)
    static let label = Font.body.weight(.semibold)
    static let unit = Font.body.weight(.medium)
    static let detail = Font.callout
    static let title = Font.body
    #else
    static let label = Font.footnote.weight(.semibold)
    static let unit = Font.subheadline.weight(.medium)
    static let detail = Font.caption
    static let title = Font.subheadline
    #endif
}
