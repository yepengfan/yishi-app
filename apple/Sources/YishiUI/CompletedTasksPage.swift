import SwiftUI
import YishiCore

/// The last row of Tasks. It opens the completed tasks on a page of their own.
struct CompletedTasksLink: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text("Completed", bundle: .module)
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, PlanningRowPlace.horizontalPadding)
            .padding(.vertical, 13)
            .planningCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tasks-completed")
    }
}

/// Every completed task, the newest first, under the day it was completed.
struct CompletedTasksPage: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @State private var search = ""
    @State private var position = ScrollPosition()
    @State private var today: Date

    let engine: PomodoroEngine
    let onRestore: (UUID) -> Void
    let onInspect: (UUID) -> Void
    let onDelete: (UUID) -> Void

    init(
        engine: PomodoroEngine, onRestore: @escaping (UUID) -> Void, onInspect: @escaping (UUID) -> Void,
        onDelete: @escaping (UUID) -> Void
    ) {
        self.engine = engine
        self.onRestore = onRestore
        self.onInspect = onInspect
        self.onDelete = onDelete
        _today = State(initialValue: engine.currentDate)
    }

    private var pageCalendar: Calendar {
        var calendar = calendar
        calendar.timeZone = timeZone
        calendar.locale = locale
        return calendar
    }

    var body: some View {
        let calendar = pageCalendar
        let days = engine.completedTaskDays(matching: search, calendar: calendar)
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(days) { day in
                    Section {
                        rows(of: day, calendar: calendar)
                    } header: {
                        Text(verbatim: PlanningFormatting.completedDayTitle(day.day, relativeTo: today, calendar: calendar))
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 6)
                            .padding(.top, 14)
                            .padding(.bottom, 8)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .scrollPosition($position)
        .accessibilityIdentifier("completed-tasks-scroll")
        .overlay {
            if days.isEmpty { emptyState }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { UndoPill(engine: engine, page: .tasks) }
        .background(YishiPalette.canvasBackground.ignoresSafeArea())
        .navigationTitle(Text("Completed", bundle: .module))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
        #else
        .searchable(text: $search, placement: .toolbar)
        #endif
        .onChange(of: search) { _, _ in position.scrollTo(edge: .top) }
        .onChange(of: scenePhase) { _, phase in if phase == .active { today = engine.currentDate } }
        .onReceive(CalendarChange.publisher) { _ in today = engine.currentDate }
    }

    private func rows(of day: CompletedTaskDay, calendar: Calendar) -> some View {
        ForEach(Array(day.tasks.enumerated()), id: \.element.id) { index, task in
            CompletedTaskRow(
                task: task, detail: PlanningFormatting.completedDetail(of: task, calendar: calendar),
                place: PlanningRowPlace(index: index, count: day.tasks.count),
                onRestore: { onRestore(task.id) }, onInspect: { onInspect(task.id) }
            )
            .contextMenu {
                Button {
                    onRestore(task.id)
                } label: {
                    Label(String(localized: "Restore to active", bundle: .module), systemImage: "arrow.uturn.backward.circle")
                }
                if engine.activeSession?.taskID != task.id {
                    Divider()
                    Button(role: .destructive) {
                        onDelete(task.id)
                    } label: {
                        Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if engine.hasCompletedTasks {
            ContentUnavailableView.search(text: search)
        } else {
            ContentUnavailableView {
                Label(String(localized: "No completed tasks", bundle: .module), systemImage: "checkmark.circle")
            }
        }
    }
}

private struct CompletedTaskRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let task: CompletedTask
    let detail: String
    let place: PlanningRowPlace
    let onRestore: () -> Void
    let onInspect: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onRestore) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.body)
                    .foregroundStyle(YishiPalette.quadrantQ2Accent)
                    .frame(minWidth: 24, minHeight: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Restore task \(task.title)", bundle: .module))
            .accessibilityIdentifier("task-restore-\(task.id)")

            Button(action: onInspect) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    if !detail.isEmpty {
                        Text(verbatim: detail)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("completed-details-\(task.id)")
        }
        .padding(.horizontal, PlanningRowPlace.horizontalPadding)
        .padding(.vertical, 11)
        .planningCard(place, separatorInset: 34)
        .planningCardPreviewShape()
    }
}
