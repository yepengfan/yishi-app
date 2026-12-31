import SwiftUI
import WidgetKit
import YishiCore

struct TaskWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: TaskWidgetSnapshot
}

struct TaskWidgetProvider: TimelineProvider {
    /// The dates of the next entries, and when to load a new timeline.
    var schedule: @Sendable (TaskWidgetSnapshot, Date, Calendar) -> (dates: [Date], reload: Date?) = {
        let dates = $0.refreshDates(after: $1, calendar: $2)
        return (dates, dates.last)
    }

    func placeholder(in context: Context) -> TaskWidgetEntry {
        TaskWidgetEntry(date: .now, snapshot: .empty)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (TaskWidgetEntry) -> Void) {
        let now = Date.now
        let snapshot = TaskWidgetStore()?.load() ?? .empty
        completion(TaskWidgetEntry(date: now, snapshot: snapshot.recalculated(at: now, calendar: .current)))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<TaskWidgetEntry>) -> Void) {
        let now = Date.now
        let snapshot = TaskWidgetStore()?.load() ?? .empty
        let calendar = Calendar.current
        let (dates, reload) = schedule(snapshot, now, calendar)
        let entries = ([now] + dates).map {
            TaskWidgetEntry(date: $0, snapshot: snapshot.recalculated(at: $0, calendar: calendar))
        }
        completion(Timeline(entries: entries, policy: reload.map(TimelineReloadPolicy.after) ?? .atEnd))
    }
}

private extension [WidgetFamily] {
    static var homeAndLockScreen: Self {
        #if os(iOS)
        [.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryRectangular, .accessoryCircular]
        #else
        [.systemSmall, .systemMedium, .systemLarge]
        #endif
    }
}

public struct NextUpWidget: Widget {
    public nonisolated static let kind = "NextUp"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: TaskWidgetProvider()) { entry in
            NextUpWidgetContent(entry: entry)
        }
        .configurationDisplayName(Text("Next Up", bundle: .module))
        .description(Text("See what’s next and start or complete tasks.", bundle: .module))
        .supportedFamilies(.homeAndLockScreen)
    }
}

public struct QuadrantsWidget: Widget {
    public nonisolated static let kind = "Quadrants"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: TaskWidgetProvider()) { entry in
            QuadrantsWidgetContent(entry: entry)
        }
        .configurationDisplayName(Text("Quadrants", bundle: .module))
        .description(Text("See your prioritized tasks in four quadrants.", bundle: .module))
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

public struct TodayWidget: Widget {
    public nonisolated static let kind = "Today"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: Self.kind, provider: TaskWidgetProvider { $0.todaySchedule(after: $1, calendar: $2) }
        ) { entry in
            TodayWidgetContent(entry: entry)
        }
        .configurationDisplayName(Text("Today", bundle: .module))
        .description(Text("See today’s focus sessions and tasks.", bundle: .module))
        .supportedFamilies(.homeAndLockScreen)
    }
}

private struct TodayWidgetContent: View {
    @Environment(\.widgetFamily) private var family
    let entry: TaskWidgetEntry

    var body: some View {
        #if os(iOS)
        switch family {
        case .accessoryInline: lockScreen(.inline)
        case .accessoryRectangular: lockScreen(.rectangular)
        case .accessoryCircular: lockScreen(.circular)
        default: homeScreen
        }
        #else
        homeScreen
        #endif
    }

    private var homeScreen: some View {
        TodayWidgetView(layout: layout, snapshot: entry.snapshot, date: entry.date)
    }

    #if os(iOS)
    private func lockScreen(_ layout: TodayLockScreenLayout) -> some View {
        TodayLockScreenView(layout: layout, snapshot: entry.snapshot, date: entry.date)
    }
    #endif

    private var layout: TodayWidgetLayout {
        switch family {
        case .systemMedium: .medium
        case .systemLarge: .large
        default: .small
        }
    }
}

private struct NextUpWidgetContent: View {
    @Environment(\.widgetFamily) private var family
    let entry: TaskWidgetEntry

    var body: some View {
        TaskWidgetView(layout: layout, snapshot: entry.snapshot, date: entry.date)
    }

    private var layout: TaskWidgetLayout {
        #if os(iOS)
        switch family {
        case .accessoryInline: return .inline
        case .accessoryRectangular: return .rectangular
        case .accessoryCircular: return .circular
        default: break
        }
        #endif
        switch family {
        case .systemMedium: return .nextMedium
        case .systemLarge: return .nextLarge
        default: return .nextSmall
        }
    }
}

private struct QuadrantsWidgetContent: View {
    @Environment(\.widgetFamily) private var family
    let entry: TaskWidgetEntry

    var body: some View {
        TaskWidgetView(
            layout: family == .systemLarge ? .quadrantsLarge : .quadrantsMedium,
            snapshot: entry.snapshot, date: entry.date
        )
    }
}
