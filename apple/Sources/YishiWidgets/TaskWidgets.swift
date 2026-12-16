import SwiftUI
import WidgetKit
import YishiCore

struct TaskWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: TaskWidgetSnapshot
}

struct TaskWidgetProvider: TimelineProvider {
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
        let dates = snapshot.refreshDates(after: now, calendar: calendar)
        let entries = ([now] + dates).map {
            TaskWidgetEntry(date: $0, snapshot: snapshot.recalculated(at: $0, calendar: calendar))
        }
        completion(Timeline(entries: entries, policy: dates.last.map(TimelineReloadPolicy.after) ?? .atEnd))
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
        .supportedFamilies(Self.families)
    }

    private static var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryRectangular, .accessoryCircular]
        #else
        [.systemSmall, .systemMedium, .systemLarge]
        #endif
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
