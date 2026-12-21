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
        GeometryReader { geometry in
            content(size: geometry.size)
        }
        // Task titles carry their own links. Everything else, including the strip, opens Schedule on today.
        .widgetURL(TaskWidgetLink.schedule)
        .containerBackground(.background, for: .widget)
    }

    @ViewBuilder
    private func content(size: CGSize) -> some View {
        let metrics = TodayWidgetMetrics(layout: layout, height: size.height)
        let day = snapshot.scheduleDay(at: date, calendar: calendar)
        switch layout {
        case .small:
            overview(day, metrics: metrics)
        case .medium:
            HStack(spacing: 14) {
                overview(day, metrics: metrics).frame(width: size.width * 0.44)
                Divider()
                taskList(snapshot.todayTasks(at: date, calendar: calendar), limit: 3, metrics: metrics)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .frame(maxHeight: .infinity)
            }
        case .large:
            let tasks = snapshot.todayTasks(at: date, calendar: calendar)
            VStack(alignment: .leading, spacing: metrics.sectionSpacing) {
                VStack(alignment: .leading, spacing: metrics.sectionSpacing) {
                    summary(day, metrics: metrics)
                        .overlay(alignment: .topTrailing) {
                            if tasks.total > 0 {
                                Text("Tasks done \(tasks.done.count)/\(tasks.total)", bundle: .module)
                                    .font(TodayWidgetFont.detail)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    strip(day, metrics: metrics)
                }
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                Divider()
                taskList(tasks, limit: 4, metrics: metrics)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .frame(maxHeight: .infinity, alignment: tasks.total == 0 ? .center : .top)
            }
        }
    }

    // The number, strip and three text lines fill the small widget, so its text stops growing at xLarge.
    private func overview(_ day: ScheduleDay, metrics: TodayWidgetMetrics) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            summary(day, metrics: metrics)
            Spacer(minLength: 0)
            strip(day, metrics: metrics)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func summary(_ day: ScheduleDay, metrics: TodayWidgetMetrics) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Today", bundle: .module)
                .font(TodayWidgetFont.label)
                .foregroundStyle(.secondary)
            // A narrow widget makes the unit smaller before it touches the number.
            ViewThatFits(in: .horizontal) {
                ForEach(TodayWidgetFont.units, id: \.self) { unit in
                    Text(countLabel(day.completedPomodoros, size: metrics.countSize, unit: unit))
                }
            }
            .monospacedDigit()
            Group {
                if day.focus.isEmpty {
                    Text("No focus yet today", bundle: .module)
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
    private func countLabel(_ count: Int, size: CGFloat, unit: Font) -> AttributedString {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        let resource = LocalizedStringResource("\(count) focus sessions", locale: locale, bundle: bundle)
        var label = AttributedString(localized: resource)
        label.font = unit.weight(.medium)
        if let number = label.range(of: count.formatted(.number.locale(locale))) {
            label[number].font = .system(size: size, weight: .semibold)
        }
        return label
    }

    @ViewBuilder
    private func strip(_ day: ScheduleDay, metrics: TodayWidgetMetrics) -> some View {
        if let strip = FocusDayStrip(day: day, now: date, calendar: calendar) {
            FocusDayStripView(strip: strip, height: metrics.stripHeight, usesColor: usesColor)
        }
    }

    @ViewBuilder
    private func taskList(_ tasks: TodayWidgetTasks, limit: Int, metrics: TodayWidgetMetrics) -> some View {
        if tasks.total == 0 {
            Text("No tasks today", bundle: .module)
                .font(TodayWidgetFont.detail)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        } else {
            // Larger text sizes show fewer whole rows instead of clipping the last one.
            ViewThatFits(in: .vertical) {
                ForEach((1...limit).reversed(), id: \.self) { count in
                    rows(tasks, limit: count, metrics: metrics)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func rows(_ tasks: TodayWidgetTasks, limit: Int, metrics: TodayWidgetMetrics) -> some View {
        let isCompact = layout == .medium
        let open = tasks.open.prefix(limit)
        let focusID = snapshot.focus(at: date)?.taskID
        let canStart = !isCompact && snapshot.canStart(at: date)
        return VStack(alignment: .leading, spacing: metrics.rowSpacing) {
            ForEach(open) { task in
                TodayWidgetTaskRow(
                    task: task, focusing: focusID == task.id, isCompact: isCompact,
                    play: canStart ? (task.id == open.first?.id ? .filled : .outlined) : nil, usesColor: usesColor
                )
                .frame(minHeight: metrics.rowHeight)
            }
            ForEach(tasks.done.prefix(limit - open.count)) { task in
                TodayWidgetDoneRow(task: task, usesColor: usesColor)
                    .frame(minHeight: metrics.rowHeight)
            }
        }
    }
}

/// Widget canvases range from 141 points high on iPad mini to 170 and more, so the shortest ones use tighter values.
struct TodayWidgetMetrics {
    let countSize: CGFloat
    let stripHeight: CGFloat
    let sectionSpacing: CGFloat
    let rowSpacing: CGFloat
    /// Rows keep their place when a timer starts and the play buttons go away.
    let rowHeight: CGFloat

    init(layout: TodayWidgetLayout, height: CGFloat) {
        let isShort = height < (layout == .large ? 300 : 120)
        countSize = isShort ? 28 : 36
        stripHeight = isShort ? 18 : 22
        sectionSpacing = isShort ? 7 : 12
        rowSpacing = isShort ? 2 : (layout == .large ? 12 : 10)
        rowHeight = layout == .large ? 32 : 28
    }
}

/// Mac text styles are smaller than their iOS namesakes, so each role names the closest native style.
enum TodayWidgetFont {
    #if os(macOS)
    static let label = Font.body.weight(.semibold)
    static let units: [Font] = [.body, .callout, .subheadline, .caption]
    static let detail = Font.callout
    static let title = Font.body
    #else
    static let label = Font.footnote.weight(.semibold)
    static let units: [Font] = [.subheadline, .footnote, .caption, .caption2]
    static let detail = Font.caption
    static let title = Font.subheadline
    #endif
}
