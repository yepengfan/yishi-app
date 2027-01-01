import SwiftUI
import WidgetKit
import YishiCore
import YishiUI

public enum TaskWidgetLayout: String, CaseIterable, Sendable {
    case nextSmall, nextMedium, nextLarge
    case inline, rectangular, circular
    case quadrantsLarge, quadrantsMedium
}

public struct TaskWidgetView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.widgetRenderingMode) private var renderingMode
    private let layout: TaskWidgetLayout
    private let snapshot: TaskWidgetSnapshot
    private let date: Date
    public init(layout: TaskWidgetLayout, snapshot: TaskWidgetSnapshot, date: Date) {
        self.layout = layout
        self.snapshot = snapshot
        self.date = date
    }

    var usesColor: Bool { renderingMode == .fullColor }
    var nextTasks: [TaskWidgetItem] { snapshot.nextTasks(at: date, calendar: calendar, includingDone: true) }
    var focus: TaskWidgetSnapshot.Focus? { snapshot.focus(at: date) }
    var canStart: Bool { snapshot.canStart(at: date) }
    private var nextUpGroups: PlanningListGroups<TaskWidgetItem> {
        snapshot.taskGroups(at: date, calendar: calendar, includingDone: !isAccessory)
    }

    public var body: some View {
        content
            .widgetURL(link)
            .containerBackground(for: .widget) {
                if isAccessory {
                    Color.clear
                } else {
                    Rectangle().fill(.background)
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch layout {
        case .inline: inline
        case .rectangular: rectangular
        case .circular: circular
        case .nextSmall, .nextMedium, .nextLarge:
            nextUp.environment(\.widgetRowMoves, snapshot.nextMoves(at: date, calendar: calendar))
        case .quadrantsLarge, .quadrantsMedium: quadrants
        }
    }

    private var isAccessory: Bool {
        switch layout {
        case .inline, .rectangular, .circular: true
        default: false
        }
    }

    private var link: URL? {
        switch layout {
        case .quadrantsLarge, .quadrantsMedium, .circular:
            return TaskWidgetLink.tasks()
        case .inline, .rectangular:
            if focus?.taskID == nil, focus != nil { return URL(string: "yishi://focus") }
            return TaskWidgetLink.tasks(focus?.taskID ?? nextUpGroups.firstUpNextTask?.id)
        default:
            return TaskWidgetLink.tasks(nextUpGroups.firstUpNextTask?.id)
        }
    }

    @ViewBuilder
    private var nextUp: some View {
        let groups = nextUpGroups
        if let next = groups.firstUpNextTask {
            let main = groups.main.dropFirst()
            let later = groups.main.isEmpty ? groups.later.dropFirst() : groups.later[...]
            switch layout {
            case .nextLarge:
                VStack(alignment: .leading, spacing: 8) {
                    TaskWidgetRadar(tasks: snapshot.tasks, nextID: nextTasks.first?.id ?? next.id, usesColor: usesColor)
                        .frame(maxHeight: 110)
                    todayHeader(count: groups.today.count)
                    nextBlock(next, horizontalActions: true)
                    if !main.isEmpty || !later.isEmpty {
                        Divider()
                        nextList(main: main, later: later, slots: 4)
                    }
                    Spacer(minLength: 0)
                }
            case .nextMedium:
                VStack(alignment: .leading, spacing: 5) {
                    todayHeader(count: groups.today.count)
                    GeometryReader { geometry in
                        HStack(alignment: .top, spacing: 10) {
                            nextBlock(next)
                                .frame(width: geometry.size.width * 0.44)
                            if !main.isEmpty || !later.isEmpty {
                                Divider()
                                nextList(main: main, later: later, slots: 3)
                            } else {
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            default:
                nextBlock(next)
            }
        } else {
            TaskWidgetEmptyState()
        }
    }

    @ViewBuilder
    private func todayHeader(count: Int) -> some View {
        if count > 0 {
            Text(verbatim: PlanningFormatting.todaySectionTitle(count: count, locale: locale))
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func nextBlock(_ task: TaskWidgetItem, horizontalActions: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if horizontalActions {
                HStack(spacing: 10) {
                    nextHeading(task)
                    widgetActions(task)
                }
                TaskWidgetEffort(task: task, focusing: focus?.taskID == task.id, usesColor: usesColor)
            } else {
                nextHeading(task)
                Spacer(minLength: 2)
                HStack(spacing: 5) {
                    TaskWidgetEffort(task: task, focusing: focus?.taskID == task.id, usesColor: usesColor)
                    Spacer(minLength: 0)
                    widgetActions(task)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func nextHeading(_ task: TaskWidgetItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                TaskWidgetQuadrantDot(quadrant: task.quadrant, usesColor: usesColor)
                if focus?.taskID == task.id {
                    Text("Focusing", bundle: .module)
                } else {
                    TaskWidgetDueText(task: task, date: date)
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            Text(verbatim: task.title)
                .font(.headline)
                .widgetTaskTitle(isDone: task.isDone)
                .lineLimit(2)
                .minimumScaleFactor(0.86)
                .privacySensitive()
            if let checklist = task.checklist {
                TaskWidgetStepLine(checklist: checklist, usesColor: usesColor, isDone: task.isDone)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func widgetActions(_ task: TaskWidgetItem) -> some View {
        HStack(spacing: 7) {
            TaskWidgetCompleteButton(task: task, compact: false)
            if canStart {
                TaskWidgetStartButton(task: task, compact: false, usesColor: usesColor)
                    .hiddenInPlace(task.isDone)
            }
        }
    }

    private func nextList(main: ArraySlice<TaskWidgetItem>, later: ArraySlice<TaskWidgetItem>, slots: Int) -> some View {
        ViewThatFits(in: .vertical) {
            nextRows(main: main, later: later, slots: slots)
            nextRows(main: main, later: later, slots: slots - 1)
            nextRows(main: main, later: later, slots: slots - 2)
            Color.clear.frame(height: 0)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func nextRows(main: ArraySlice<TaskWidgetItem>, later: ArraySlice<TaskWidgetItem>, slots: Int) -> some View {
        let visibleMain = main.prefix(slots)
        let visibleLater = later.prefix(max(0, slots - visibleMain.count - 1))

        return VStack(alignment: .leading, spacing: layout == .nextLarge ? 5 : 3) {
            ForEach(visibleMain) { nextRow($0, showsCalendarDate: false) }
            if !visibleLater.isEmpty {
                Text(verbatim: PlanningFormatting.laterSectionTitle(count: later.count, locale: locale))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                ForEach(visibleLater) { nextRow($0, showsCalendarDate: true) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func nextRow(_ task: TaskWidgetItem, showsCalendarDate: Bool) -> some View {
        TaskWidgetRow(
            task: task, destination: TaskWidgetLink.tasks(task.id), focused: focus?.taskID == task.id,
            isNext: false, allowStart: false, showsQuadrant: true, compact: false, usesColor: usesColor,
            due: TaskWidgetRowDue(date: date, showsCalendarDate: showsCalendarDate)
        )
        .frame(minHeight: layout == .nextLarge ? 23 : 18)
    }

    @ViewBuilder
    private var quadrants: some View {
        if nextTasks.isEmpty {
            TaskWidgetEmptyState()
        } else {
            let limit = layout == .quadrantsLarge ? 4 : 1
            TaskWidgetQuadrants(
                buckets: snapshot.quadrantBuckets(at: date, calendar: calendar, limit: limit),
                urgentCount: snapshot.taskCount(isUrgent: true), onTrackCount: snapshot.taskCount(isUrgent: false),
                nextID: nextTasks.first?.id, focusID: focus?.taskID, canStart: canStart,
                isCompact: limit == 1, usesColor: usesColor
            )
            .environment(\.widgetRowMoves, snapshot.quadrantMoves(at: date, limit: limit, calendar: calendar))
        }
    }

    private var inline: some View {
        Group {
            if let title = focus?.title ?? nextUpGroups.firstUpNextTask?.title {
                Label {
                    Text(verbatim: title).privacySensitive()
                } icon: {
                    Image(systemName: focus == nil ? "play.fill" : "scope")
                }
            } else {
                Label {
                    Text("All done", bundle: .module)
                } icon: {
                    Image(systemName: "checkmark")
                }
            }
        }
    }

    private var rectangular: some View {
        let next = nextUpGroups.firstUpNextTask
        return Group {
            if let title = focus?.title ?? next?.title {
                VStack(alignment: .leading, spacing: 2) {
                    Group {
                        if focus == nil {
                            Text("Next", bundle: .module)
                        } else {
                            Text("Focusing", bundle: .module)
                        }
                    }
                    .font(.caption2.weight(.semibold))
                    .widgetAccentable()
                    Text(verbatim: title)
                        .font(.headline)
                        .lineLimit(1)
                        .privacySensitive()
                    let item = focus.map { focus in snapshot.tasks.first { $0.id == focus.taskID } }
                        ?? next
                    if let checklist = item?.checklist {
                        TaskWidgetStepLine(checklist: checklist, usesColor: usesColor)
                    } else if let item {
                        TaskWidgetDueText(task: item, date: date)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TaskWidgetEmptyState()
            }
        }
    }

    private var circular: some View {
        let today = snapshot.today(at: date, calendar: calendar)
        return Gauge(value: Double(today.completed), in: 0...Double(max(1, today.total))) {
            Text("Today", bundle: .module)
        } currentValueLabel: {
            VStack(spacing: 1) {
                if snapshot.tasks.isEmpty && today.total == 0 {
                    Image(systemName: "checkmark")
                        .accessibilityLabel(Text("All done", bundle: .module))
                } else {
                    Text("\(today.completed)/\(today.total)", bundle: .module)
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                }
                Text("Today", bundle: .module)
                    .font(.system(size: 8))
                    .accessibilityHidden(true)
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
    }
}

private extension PlanningListGroups {
    var firstUpNextTask: Item? { today.first ?? undated.first ?? later.first }
}
